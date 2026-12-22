import Foundation

public struct DecodedAddress: Equatable {
    public let network: DogecoinNetwork
    public let hash160: Data
    public let address: String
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
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = try Base58.decodeCheck(trimmed)
        guard payload.count == 21 else { throw WalletError.invalidAddress }
        let version = payload[0]
        let network: DogecoinNetwork
        switch version {
        case DogecoinNetwork.mainnet.p2pkhVersion: network = .mainnet
        case DogecoinNetwork.testnet.p2pkhVersion: network = .testnet
        default: throw WalletError.invalidAddress
        }
        if let expected, expected != network { throw WalletError.wrongNetwork }
        return DecodedAddress(network: network, hash160: payload.subdata(in: 1..<21), address: trimmed)
    }

    public static func isValid(_ address: String, network: DogecoinNetwork) -> Bool {
        (try? decode(address, expected: network)) != nil
    }

    public static func parsePaymentURI(_ raw: String, network: DogecoinNetwork) throws -> (address: String, amountKoinu: Int64?) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("dogecoin:") {
            text = String(text.dropFirst("dogecoin:".count))
        }
        let parts = text.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let address = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
        _ = try decode(address, expected: network)
        var amount: Int64?
        if parts.count == 2 {
            for pair in parts[1].split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1)
                if kv.count == 2, kv[0].lowercased() == "amount" {
                    amount = try Amount.parseDoge(String(kv[1]))
                }
            }
        }
        return (address, amount)
    }

    public static func paymentURI(_ address: String) -> String {
        "dogecoin:\(address)"
    }

    public static func p2pkhScript(hash160: Data) -> Data {
        var script = Data([0x76, 0xa9, 0x14])
        script.append(hash160)
        script.append(contentsOf: [0x88, 0xac])
        return script
    }
}
