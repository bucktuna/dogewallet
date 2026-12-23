import Foundation

public enum BroadcastTxid {
    private static let alreadyAcceptedPhrases = [
        "already exists",
        "txn-already-known",
        "transaction already in block chain",
        "already in block chain",
        "txn-already-in-mempool",
        "already in mempool",
    ]

    public static func fromRawHex(_ rawTxHex: String) throws -> String {
        let txid = try TransactionParser.txid(rawHex: rawTxHex)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard Outpoint.isValidTxid(txid) else { throw WalletError.invalidOutpoint }
        return txid
    }

    /// True when a broadcast error means this exact transaction is already in the
    /// mempool or chain. Other HTTP 400s, including a conflicting spend with a
    /// different txid, stay failures.
    public static func isAlreadyAccepted(errorMessage: String, expectedTxid: String) -> Bool {
        let expected = expectedTxid.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Outpoint.isValidTxid(expected) else { return false }
        let lower = errorMessage.lowercased()
        guard alreadyAcceptedPhrases.contains(where: { lower.contains($0) }) else { return false }
        let hashes = txids(in: errorMessage)
        return hashes.isEmpty || hashes.contains(expected)
    }

    private static func txids(in message: String) -> [String] {
        let pattern = try? NSRegularExpression(pattern: "[0-9a-fA-F]{64}")
        let range = NSRange(message.startIndex..<message.endIndex, in: message)
        return pattern?.matches(in: message, range: range).compactMap { match in
            Range(match.range, in: message).map { String(message[$0]).lowercased() }
        } ?? []
    }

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
