import Foundation

public enum ApiURL {
    public static func requireHttps(_ raw: String) throws -> String {
        guard raw.count <= 2048 else {
            throw WalletError.network("API URL must use https:// and include a host.")
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard trimmed.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F }) else {
            throw WalletError.network("API URL must use https:// and include a host.")
        }
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              let host = url.host,
              !host.isEmpty
        else {
            throw WalletError.network("API URL must use https:// and include a host.")
        }
        return trimmed
    }
}
