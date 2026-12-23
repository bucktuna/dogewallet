import Foundation

/// Default SoChain v3 backend, plus migration off the old BlockCypher defaults
/// so existing installs pick up SoChain without wiping the wallet.
public enum ApiBackend {
    public static let sochainBaseURL = "https://sochain.com/api/v3"
    public static let legacyBlockCypherMainnet = "https://api.blockcypher.com/v1/doge/main"
    public static let legacyBlockCypherTestnet = "https://api.blockcypher.com/v1/doge/test3"

    public static func resolveStoredURL(_ stored: String?, network: DogecoinNetwork) -> String {
        let trimmed = stored?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty { return network.defaultAPIBaseURL }
        let https = (try? ApiURL.requireHttps(trimmed)) ?? network.defaultAPIBaseURL
        return isLegacyDefaultBlockCypher(https) ? sochainBaseURL : https
    }

    public static func isLegacyDefaultBlockCypher(_ url: String) -> Bool {
        let normalized = url.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return normalized.caseInsensitiveCompare(legacyBlockCypherMainnet) == .orderedSame ||
            normalized.caseInsensitiveCompare(legacyBlockCypherTestnet) == .orderedSame
    }

    public static func isSoChain(_ url: String) -> Bool {
        url.lowercased().contains("sochain.com")
    }

    public static func isBlockCypher(_ url: String) -> Bool {
        url.lowercased().contains("blockcypher.com") || url.contains("/v1/doge/")
    }
}
