import Foundation

public enum Outpoint {
    public static func isValidTxid(_ txid: String) -> Bool {
        guard txid.count == 64 else { return false }
        return txid.unicodeScalars.allSatisfy { scalar in
            (scalar >= "0" && scalar <= "9")
                || (scalar >= "a" && scalar <= "f")
                || (scalar >= "A" && scalar <= "F")
        }
    }

    public static func validate(txid: String, vout: Int) throws {
        guard isValidTxid(txid) else { throw WalletError.invalidOutpoint }
        guard vout >= 0, UInt32(exactly: vout) != nil else { throw WalletError.invalidOutpoint }
    }

    public static func uint32Vout(_ vout: Int) throws -> UInt32 {
        guard let value = UInt32(exactly: vout), vout >= 0 else { throw WalletError.invalidOutpoint }
        return value
    }
}
