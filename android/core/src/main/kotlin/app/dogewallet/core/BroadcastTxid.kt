package app.dogewallet.core

object BroadcastTxid {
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
