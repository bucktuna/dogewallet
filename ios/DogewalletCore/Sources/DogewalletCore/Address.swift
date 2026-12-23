import Foundation

public enum AddressType: Equatable {
    case p2pkh
    case p2sh
}

public struct DecodedAddress: Equatable {
    public let network: DogecoinNetwork
    public let hash160: Data
    public let address: String
    public let type: AddressType
}

public enum DogecoinAddress {
    public static func p2pkh(publicKeyCompressed: Data, network: DogecoinNetwork) -> String {
        var payload = Data([network.p2pkhVersion])
        payload.append(Hashes.hash160(publicKeyCompressed))
        return Base58.encodeCheck(payload)
    }

    public static func wif(privateKey: Data, network: DogecoinNetwork) -> String {
        var payload = Data([network.wifVersion])
        payload.append(privateKey)
        payload.append(0x01)
        return Base58.encodeCheck(payload)
    }

    public static func decode(_ address: String, expected: DogecoinNetwork? = nil) throws -> DecodedAddress {
        guard address.count <= 128 else { throw WalletError.invalidAddress }
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 128 else { throw WalletError.invalidAddress }
        guard trimmed.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F }) else {
            throw WalletError.invalidAddress
        }
        let payload = try Base58.decodeCheck(trimmed)
        guard payload.count == 21 else { throw WalletError.invalidAddress }
        let version = payload[0]
        let network: DogecoinNetwork
        let type: AddressType
        switch version {
        case DogecoinNetwork.mainnet.p2pkhVersion:
            network = .mainnet
            type = .p2pkh
        case DogecoinNetwork.mainnet.p2shVersion:
            network = .mainnet
            type = .p2sh
        case DogecoinNetwork.testnet.p2pkhVersion:
            network = .testnet
            type = .p2pkh
        case DogecoinNetwork.testnet.p2shVersion:
            network = .testnet
            type = .p2sh
        default:
            throw WalletError.invalidAddress
        }
        if let expected, expected != network { throw WalletError.wrongNetwork }
        return DecodedAddress(network: network, hash160: payload.subdata(in: 1..<21), address: trimmed, type: type)
    }

    public static func isValid(_ address: String, network: DogecoinNetwork) -> Bool {
        (try? decode(address, expected: network)) != nil
    }

    public static func parsePaymentURI(_ raw: String, network: DogecoinNetwork) throws -> (address: String, amountKoinu: Int64?) {
        guard raw.count <= 2048 else { throw WalletError.invalidAddress }
        var text = raw
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F }) else {
            throw WalletError.invalidAddress
        }
        let lower = text.lowercased()
        if lower.hasPrefix("dogecoin:") {
            text = String(text.dropFirst("dogecoin:".count))
        } else if lower.hasPrefix("doge:") {
            text = String(text.dropFirst("doge:".count))
        }
        while text.hasPrefix("/") {
            text = String(text.dropFirst())
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = text.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        var address = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
        while address.hasSuffix("/") {
            address = String(address.dropLast())
        }
        _ = try decode(address, expected: network)
        var amount: Int64?
        var sawAmount = false
        if parts.count == 2 {
            for pair in parts[1].split(separator: "&") {
                if pair.isEmpty { continue }
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let key = decodeQuery(String(kv[0])).trimmingCharacters(in: .whitespacesAndNewlines)
                let value = kv.count == 2 ? decodeQuery(String(kv[1])).trimmingCharacters(in: .whitespacesAndNewlines) : ""
                let required = key.lowercased().hasPrefix("req-")
                let name = required ? String(key.dropFirst(4)) : key
                if name.lowercased() == "amount" {
                    if sawAmount { throw WalletError.duplicatePaymentAmount }
                    sawAmount = true
                    guard !value.isEmpty else { throw WalletError.invalidAmount }
                    amount = try Amount.parseDoge(value)
                } else if name.lowercased() == "label" || name.lowercased() == "message" {
                    continue
                } else if required {
                    throw WalletError.invalidAddress
                }
            }
        }
        return (address, amount)
    }

    public static func paymentURI(_ address: String) -> String {
        "dogecoin:\(address)"
    }

    public static func outputScript(_ decoded: DecodedAddress) throws -> Data {
        switch decoded.type {
        case .p2pkh: return try p2pkhScript(hash160: decoded.hash160)
        case .p2sh: return try p2shScript(hash160: decoded.hash160)
        }
    }

    public static func p2pkhScript(hash160: Data) throws -> Data {
        guard hash160.count == 20 else { throw WalletError.invalidAddress }
        var script = Data([0x76, 0xa9, 0x14])
        script.append(hash160)
        script.append(contentsOf: [0x88, 0xac])
        return script
    }

    public static func p2shScript(hash160: Data) throws -> Data {
        guard hash160.count == 20 else { throw WalletError.invalidAddress }
        var script = Data([0xa9, 0x14])
        script.append(hash160)
        script.append(0x87)
        return script
    }

    private static func decodeQuery(_ value: String) -> String {
        value.removingPercentEncoding ?? value
    }
}
