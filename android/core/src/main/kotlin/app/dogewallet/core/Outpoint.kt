package app.dogewallet.core

object Outpoint {
    private val txidPattern = Regex("^[0-9a-fA-F]{64}$")

    fun isValidTxid(txid: String): Boolean = txidPattern.matches(txid)

    fun requireValid(txid: String, vout: Int) {
        require(isValidTxid(txid)) { "txid must be 32-byte hex" }
        require(vout >= 0) { "vout must be >= 0" }
    }
}
