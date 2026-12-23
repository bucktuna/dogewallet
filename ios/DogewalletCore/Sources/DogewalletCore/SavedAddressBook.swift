import Foundation

public struct SavedAddress: Equatable, Codable, Sendable, Identifiable {
    public var id: String { "\(network.rawValue):\(address)" }
    public var address: String
    public var label: String
    public var network: DogecoinNetwork

    public init(address: String, label: String, network: DogecoinNetwork) {
        self.address = address
        self.label = label
        self.network = network
    }
}

/// Local address-book rules: validate Dogecoin addresses, trim/cap labels,
/// and deduplicate by address so a re-save updates the label.
public enum SavedAddressBook {
    public static let maxLabelLength = 24

    public static func normalizeLabel(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw WalletError.network("Enter a short label.") }
        guard trimmed.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F }) else {
            throw WalletError.network("Label contains invalid characters.")
        }
        if trimmed.count <= maxLabelLength { return trimmed }
        return String(trimmed.prefix(maxLabelLength))
    }

    public static func normalizeAddress(_ raw: String, network: DogecoinNetwork) throws -> String {
        try DogecoinAddress.decode(raw, expected: network).address
    }

    public static func upsert(
        _ existing: [SavedAddress],
        address: String,
        label: String,
        network: DogecoinNetwork
    ) throws -> [SavedAddress] {
        let normalizedAddress = try normalizeAddress(address, network: network)
        let normalizedLabel = try normalizeLabel(label)
        let without = existing.filter { !($0.network == network && $0.address == normalizedAddress) }
        return without + [SavedAddress(address: normalizedAddress, label: normalizedLabel, network: network)]
    }

    public static func remove(
        _ existing: [SavedAddress],
        address: String,
        network: DogecoinNetwork
    ) -> [SavedAddress] {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        return existing.filter { !($0.network == network && $0.address == trimmed) }
    }

    public static func forNetwork(_ existing: [SavedAddress], network: DogecoinNetwork) -> [SavedAddress] {
        existing.filter { $0.network == network }
    }

    public static func find(
        _ existing: [SavedAddress],
        address: String,
        network: DogecoinNetwork
    ) -> SavedAddress? {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        return existing.first { $0.network == network && $0.address == trimmed }
    }

    public static func encode(_ entries: [SavedAddress]) throws -> Data {
        try JSONEncoder().encode(entries)
    }

    public static func decode(_ data: Data?) -> [SavedAddress] {
        guard let data, !data.isEmpty else { return [] }
        guard let decoded = try? JSONDecoder().decode([SavedAddress].self, from: data) else { return [] }
        return decoded.reduce(into: [SavedAddress]()) { acc, entry in
            if let next = try? upsert(acc, address: entry.address, label: entry.label, network: entry.network) {
                acc = next
            }
        }
    }
}
