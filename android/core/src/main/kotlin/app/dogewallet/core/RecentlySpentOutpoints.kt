package app.dogewallet.core

/**
 * Remembers outpoints spent by a successful broadcast so the next send does not
 * reuse them while the explorer UTXO cache is still stale.
 */
class RecentlySpentOutpoints(
    private val ttlMs: Long = DEFAULT_TTL_MS,
) {
    private val recordedAtMs = linkedMapOf<String, Long>()

    @Synchronized
    fun record(utxos: List<Utxo>, nowMs: Long = System.currentTimeMillis()) {
        prune(nowMs)
        for (utxo in utxos) {
            recordedAtMs[key(utxo)] = nowMs
        }
    }

    @Synchronized
    fun filter(utxos: List<Utxo>, nowMs: Long = System.currentTimeMillis()): List<Utxo> {
        prune(nowMs)
        val present = utxos.map { key(it) }.toSet()
        recordedAtMs.keys.retainAll(present)
        return utxos.filter { key(it) !in recordedAtMs }
    }

    @Synchronized
    fun clear() {
        recordedAtMs.clear()
    }

    private fun prune(nowMs: Long) {
        recordedAtMs.entries.removeAll { nowMs - it.value >= ttlMs }
    }

    companion object {
        const val DEFAULT_TTL_MS = 15 * 60 * 1000L

        fun key(utxo: Utxo): String = "${utxo.txid.lowercase()}:${utxo.vout}"
    }
}
