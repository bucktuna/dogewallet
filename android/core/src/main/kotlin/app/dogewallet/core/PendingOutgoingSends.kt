package app.dogewallet.core

import app.dogewallet.core.network.HistoryItem

/**
 * Keeps a just-broadcast outgoing transaction visible, and prevents a stale
 * explorer balance from snapping back up, until the API indexes that txid.
 */
class PendingOutgoingSends(
    private val ttlMs: Long = DEFAULT_TTL_MS,
) {
    private val pending = linkedMapOf<String, PendingOutgoing>()

    @Synchronized
    fun record(
        txid: String,
        spentKoinu: Long,
        timestampEpochSeconds: Long,
        nowMs: Long = System.currentTimeMillis(),
    ) {
        prune(nowMs)
        pending[txid.lowercase()] = PendingOutgoing(
            txid = txid,
            spentKoinu = spentKoinu,
            timestampEpochSeconds = timestampEpochSeconds,
            recordedAtMs = nowMs,
        )
    }

    @Synchronized
    fun merge(
        apiBalanceKoinu: Long,
        apiHistory: List<HistoryItem>,
        nowMs: Long = System.currentTimeMillis(),
    ): MergedWalletSurface {
        prune(nowMs)
        val indexed = apiHistory.map { it.txid.lowercase() }.toSet()
        pending.keys.retainAll { it !in indexed }
        val unindexed = pending.values.toList()
        val history = unindexed.map { it.toHistoryItem() } +
            apiHistory.filter { it.txid.lowercase() !in pending }
        val balance = if (unindexed.isEmpty()) {
            apiBalanceKoinu
        } else {
            val unindexedSpentSum = unindexed.fold(0L) { sum, item -> Amount.add(sum, item.spentKoinu) }
            maxOf(0L, Amount.subtract(apiBalanceKoinu, unindexedSpentSum))
        }
        return MergedWalletSurface(balanceKoinu = balance, history = history)
    }

    @Synchronized
    fun hasUnindexed(): Boolean = pending.isNotEmpty()

    @Synchronized
    fun clear() {
        pending.clear()
    }

    private fun prune(nowMs: Long) {
        pending.entries.removeAll { nowMs - it.value.recordedAtMs >= ttlMs }
    }

    companion object {
        const val DEFAULT_TTL_MS = 15 * 60 * 1000L
    }
}

data class PendingOutgoing(
    val txid: String,
    val spentKoinu: Long,
    val timestampEpochSeconds: Long,
    val recordedAtMs: Long,
) {
    fun toHistoryItem(): HistoryItem = HistoryItem(
        txid = txid,
        amountKoinu = -spentKoinu,
        confirmations = 0,
        timestampEpochSeconds = timestampEpochSeconds,
        incoming = false,
    )
}

data class MergedWalletSurface(
    val balanceKoinu: Long,
    val history: List<HistoryItem>,
)
