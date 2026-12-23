package app.dogewallet.core

object BroadcastTxid {
    private val alreadyAcceptedPhrases = listOf(
        "already exists",
        "txn-already-known",
        "transaction already in block chain",
        "already in block chain",
        "txn-already-in-mempool",
        "already in mempool",
    )
    private val txidPattern = Regex("[0-9a-fA-F]{64}")

    fun fromRawHex(rawTxHex: String): String {
        val txid = TransactionParser.txid(rawTxHex).trim().lowercase()
        require(Outpoint.isValidTxid(txid)) { "local signed txid is invalid" }
        return txid
    }

    /**
     * True when a broadcast error means this exact transaction is already in the
     * mempool or chain. Other HTTP 400s, including a conflicting spend with a
     * different txid, stay failures.
     */
    fun isAlreadyAccepted(errorMessage: String, expectedTxid: String): Boolean {
        val expected = expectedTxid.trim().lowercase()
        if (!Outpoint.isValidTxid(expected)) return false
        val lower = errorMessage.lowercase()
        if (alreadyAcceptedPhrases.none { lower.contains(it) }) return false
        val hashes = txidPattern.findAll(errorMessage).map { it.value.lowercase() }.toList()
        return hashes.isEmpty() || expected in hashes
    }

    /**
     * Compare the API broadcast txid with the locally computed signed txid.
     * Returns the local lowercase txid. Never substitutes the server string.
     */
    fun verifiedLocalTxid(serverTxid: String, localTxid: String): String {
        val local = localTxid.trim().lowercase()
        val server = serverTxid.trim().lowercase()
        require(Outpoint.isValidTxid(local)) { "local signed txid is invalid" }
        require(Outpoint.isValidTxid(server)) { "broadcast response txid is malformed" }
        require(server == local) {
            "broadcast txid mismatch: server returned $server, local signed txid is $local"
        }
        return local
    }
}
