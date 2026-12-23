import Foundation

/// App credentials for the official SoundCloud API. They come from build
/// settings (Config/SoundCloud.xcconfig) through Info.plist and are never
/// written into source code.
struct SoundCloudConfig {
    static let redirectURI = "soundo://oauth/callback"
    static let callbackScheme = "soundo"

    let clientID: String
    let clientSecret: String

    /// SoundCloud requires both values for the token exchange, even with PKCE.
    var isConfigured: Bool { !clientID.isEmpty && !clientSecret.isEmpty }

    static func fromBundle(_ bundle: Bundle = .main) -> SoundCloudConfig {
        func value(_ key: String) -> String {
            let raw = (bundle.object(forInfoDictionaryKey: key) as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            // An unexpanded build setting means it was never filled in.
            return raw.hasPrefix("$(") ? "" : raw
        }
        return SoundCloudConfig(
            clientID: value("SoundCloudClientID"),
            clientSecret: value("SoundCloudClientSecret")
        )
    }
}
