import Foundation

public enum BroadcastTxid {
    /// Compare the API broadcast txid with the locally computed signed txid.
    /// Returns the local lowercase txid. Never substitutes the server string.
    public static func verifiedLocalTxid(serverTxid: String, localTxid: String) throws -> String {
        let local = localTxid.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let server = serverTxid.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Outpoint.isValidTxid(local) else {
            throw WalletError.invalidOutpoint
        }
        guard Outpoint.isValidTxid(server) else {
            throw WalletError.malformedBroadcastTxid
        }
        guard server == local else {
            throw WalletError.broadcastTxidMismatch(server: server, local: local)
        }
        return local
    }
}
