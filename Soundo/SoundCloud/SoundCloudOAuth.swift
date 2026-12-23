import CryptoKit
import Foundation

/// OAuth 2.1 Authorization Code + PKCE building blocks, following
/// https://developers.soundcloud.com/docs/api/guide (no UI, no storage).
enum PKCE {
    static func randomString(byteCount: Int = 48) -> String {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<byteCount).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        return base64URL(Data(bytes))
    }

    static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

enum SoundCloudOAuth {
    static let authorizeURL = "https://secure.soundcloud.com/authorize"
    static let tokenURL = URL(string: "https://secure.soundcloud.com/oauth/token")!

    static func authorizationURL(clientID: String, challenge: String, state: String) -> URL {
        var components = URLComponents(string: authorizeURL)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: SoundCloudConfig.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "display", value: "popup")
        ]
        return components.url!
    }

    /// Returns the authorization code after checking the state value.
    static func code(fromCallback url: URL, expectedState: String) -> String? {
        guard url.scheme == SoundCloudConfig.callbackScheme,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              items.first(where: { $0.name == "state" })?.value == expectedState,
              let code = items.first(where: { $0.name == "code" })?.value,
              !code.isEmpty else { return nil }
        return code
    }

    static func formRequest(to url: URL, fields: [(String, String)]) -> URLRequest {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let body = fields.map { name, value in
            "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&")

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Accept")
        request.httpBody = Data(body.utf8)
        return request
    }
}
