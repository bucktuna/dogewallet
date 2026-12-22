import Foundation

public enum Hex {
    public static func encode(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    public static func decode(_ hex: String) throws -> Data {
        var clean = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.hasPrefix("0x") || clean.hasPrefix("0X") {
            clean = String(clean.dropFirst(2))
        }
        guard clean.count % 2 == 0 else { throw WalletError.invalidHex }
        var data = Data(capacity: clean.count / 2)
        var index = clean.startIndex
        while index < clean.endIndex {
            let next = clean.index(index, offsetBy: 2)
            guard let byte = UInt8(clean[index..<next], radix: 16) else { throw WalletError.invalidHex }
            data.append(byte)
            index = next
        }
        return data
    }
}

public enum WalletError: Error, LocalizedError, Equatable {
    case invalidHex
    case invalidMnemonic
    case invalidAddress
    case wrongNetwork
    case invalidAmount
    case insufficientFunds
    case dustAmount
    case signingFailed
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .invalidHex: return "Invalid hexadecimal value."
        case .invalidMnemonic: return "That recovery phrase is not valid."
        case .invalidAddress: return "That Dogecoin address is not valid."
        case .wrongNetwork: return "That address belongs to a different network."
        case .invalidAmount: return "Enter a valid DOGE amount."
        case .insufficientFunds: return "Insufficient funds for this payment and fee."
        case .dustAmount: return "Amount is below the 0.01 DOGE dust limit."
        case .signingFailed: return "Could not sign the transaction."
        case .network(let message): return message
        }
    }
}
