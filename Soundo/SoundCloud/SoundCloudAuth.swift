import AuthenticationServices
import Foundation
import Security
import UIKit

struct SoundCloudTokens: Codable {
    var accessToken: String
    var refreshToken: String?
    var expiresAt: Date
}

private struct TokenResponse: Decodable {
    let accessToken: String
    let refreshToken: String?
    let expiresIn: Double?
}

/// Sign in with SoundCloud. The user types their password only on
/// SoundCloud's own page, shown by ASWebAuthenticationSession. Soundo never
/// sees it.
@MainActor
final class SoundCloudAuth: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published private(set) var isConnected = false
    @Published private(set) var isWorking = false
    @Published var errorMessage: String?

    let config: SoundCloudConfig
    var isConfigured: Bool { config.isConfigured }

    private var tokens: SoundCloudTokens?
    private var webSession: ASWebAuthenticationSession?
    private var refreshTask: Task<SoundCloudTokens, Error>?
    private let session = URLSession(configuration: .ephemeral)

    init(config: SoundCloudConfig = .fromBundle()) {
        self.config = config
        super.init()
        if config.isConfigured, let saved = TokenStore.load() {
            tokens = saved
            isConnected = true
        }
    }

    func connect() async {
        guard config.isConfigured else {
            errorMessage = "No SoundCloud API credentials are set up in this build."
            return
        }
        isWorking = true
        errorMessage = nil
        defer {
            isWorking = false
            webSession = nil
        }

        let verifier = PKCE.randomString()
        let state = PKCE.randomString(byteCount: 24)
        let url = SoundCloudOAuth.authorizationURL(
            clientID: config.clientID,
            challenge: PKCE.challenge(for: verifier),
            state: state
        )

        do {
            let callback = try await authorize(url)
            guard let code = SoundCloudOAuth.code(fromCallback: callback, expectedState: state) else {
                errorMessage = "SoundCloud didn't grant access."
                return
            }
            let fresh = try await requestTokens([
                ("grant_type", "authorization_code"),
                ("client_id", config.clientID),
                ("client_secret", config.clientSecret),
                ("redirect_uri", SoundCloudConfig.redirectURI),
                ("code_verifier", verifier),
                ("code", code)
            ])
            store(fresh)
            isConnected = true
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // The user closed the sign-in sheet.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Revokes this app's access and deletes the saved tokens.
    func disconnect() async {
        if let token = tokens?.accessToken {
            var request = URLRequest(url: URL(string: "https://api.soundcloud.com/disconnect")!)
            request.httpMethod = "POST"
            request.setValue("OAuth \(token)", forHTTPHeaderField: "Authorization")
            _ = try? await session.data(for: request)
        }
        forget()
    }

    func validAccessToken(forceRefresh: Bool = false) async throws -> String {
        guard let current = tokens else { throw MusicSourceError.notConnected }
        if !forceRefresh && current.expiresAt > Date().addingTimeInterval(60) {
            return current.accessToken
        }
        return try await refresh().accessToken
    }

    /// Refresh tokens are single-use, so only one refresh runs at a time.
    private func refresh() async throws -> SoundCloudTokens {
        if let refreshTask { return try await refreshTask.value }
        guard let refreshToken = tokens?.refreshToken else {
            forget()
            throw MusicSourceError.notConnected
        }
        let task = Task { () throws -> SoundCloudTokens in
            try await self.requestTokens([
                ("grant_type", "refresh_token"),
                ("client_id", self.config.clientID),
                ("client_secret", self.config.clientSecret),
                ("refresh_token", refreshToken)
            ])
        }
        refreshTask = task
        defer { refreshTask = nil }
        do {
            let fresh = try await task.value
            store(fresh)
            return fresh
        } catch MusicSourceError.server(let code) where code == 400 || code == 401 {
            forget()
            throw MusicSourceError.notConnected
        }
    }

    private func requestTokens(_ fields: [(String, String)]) async throws -> SoundCloudTokens {
        let request = SoundCloudOAuth.formRequest(to: SoundCloudOAuth.tokenURL, fields: fields)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw MusicSourceError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw MusicSourceError.server(http.statusCode) }
        let decoded = try JSONDecoder.soundCloud.decode(TokenResponse.self, from: data)
        return SoundCloudTokens(
            accessToken: decoded.accessToken,
            refreshToken: decoded.refreshToken,
            expiresAt: Date().addingTimeInterval(decoded.expiresIn ?? 3600)
        )
    }

    private func authorize(_ url: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let webSession = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: SoundCloudConfig.callbackScheme
            ) { callback, error in
                if let callback {
                    continuation.resume(returning: callback)
                } else {
                    continuation.resume(throwing: error ?? MusicSourceError.invalidResponse)
                }
            }
            webSession.presentationContextProvider = self
            self.webSession = webSession
            if !webSession.start() {
                continuation.resume(throwing: MusicSourceError.unavailable("The sign-in page couldn't be opened."))
            }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return scene?.windows.first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }

    private func store(_ fresh: SoundCloudTokens) {
        tokens = fresh
        if !TokenStore.save(fresh) {
            errorMessage = "Signed in, but the session couldn't be saved on this device."
        }
    }

    private func forget() {
        tokens = nil
        TokenStore.delete()
        isConnected = false
    }
}

/// Tokens are kept in the Keychain, on this device only.
private enum TokenStore {
    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.kkaixzz.soundo.soundcloud",
            kSecAttrAccount as String: "tokens"
        ]
    }

    static func save(_ tokens: SoundCloudTokens) -> Bool {
        guard let data = try? JSONEncoder().encode(tokens) else { return false }
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func load() -> SoundCloudTokens? {
        var search = query
        search[kSecReturnData as String] = true
        search[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(SoundCloudTokens.self, from: data)
    }

    static func delete() {
        SecItemDelete(query as CFDictionary)
    }
}
