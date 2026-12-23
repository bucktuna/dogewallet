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
    case duplicatePaymentAmount
    case insufficientFunds
    case dustAmount
    case signingFailed
    case invalidTransaction
    case unverifiedUtxo(String)
    case feeTooHigh
    case duplicateOutpoint
    case invalidOutpoint
    case invalidDerivationIndex
    case previewFeeMismatch
    case malformedBroadcastTxid
    case broadcastTxidMismatch(server: String, local: String)
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .invalidHex: return "Invalid hexadecimal value."
        case .invalidMnemonic: return "That recovery phrase is not valid."
        case .invalidAddress: return "That Dogecoin address is not valid."
        case .wrongNetwork: return "That address belongs to a different network."
        case .invalidAmount: return "Enter a valid DOGE amount."
        case .duplicatePaymentAmount: return "This payment request has more than one amount."
        case .insufficientFunds: return "Insufficient funds for this payment and fee."
        case .dustAmount: return "Amount is below the 0.01 DOGE dust limit."
        case .signingFailed: return "Could not sign the transaction."
        case .invalidTransaction: return "A previous transaction could not be parsed."
        case .unverifiedUtxo(let message): return message
        case .feeTooHigh: return "Transaction fee exceeds the 100 DOGE maximum."
        case .duplicateOutpoint: return "The same transaction output was listed more than once."
        case .invalidOutpoint: return "A transaction outpoint is invalid."
        case .invalidDerivationIndex: return "BIP44 change or address index is invalid."
        case .previewFeeMismatch: return "The signed transaction fee does not match the preview."
        case .malformedBroadcastTxid: return "Broadcast response txid is malformed."
        case .broadcastTxidMismatch(let server, let local):
            return "Broadcast txid mismatch: server returned \(server), local signed txid is \(local)."
        case .network(let message): return message
        }
    }
}
