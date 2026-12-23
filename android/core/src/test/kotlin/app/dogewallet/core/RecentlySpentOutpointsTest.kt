package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class RecentlySpentOutpointsTest {
    private val script = ByteArray(25) { 0x51 }
    private val spent = Utxo("aa".repeat(32), 0, 3_000_000_000L)
    private val remaining = Utxo("bb".repeat(32), 1, 2_000_000_000L)

    @Test
    fun recentlySpentOutpointsAreFilteredFromCoinSelection() {
        val tracker = RecentlySpentOutpoints(ttlMs = 15 * 60 * 1000L)
        tracker.record(listOf(spent), nowMs = 1_000L)
        val available = tracker.filter(listOf(spent, remaining), nowMs = 2_000L)
        assertEquals(listOf(remaining), available)
        val plan = CoinSelection.plan(available, 500_000_000L, false, script, script)
        assertEquals(listOf(remaining.txid), plan.selected.map { it.txid })
    }

    @Test
    fun spentOutpointsAreForgottenWhenTheyDisappearFromTheApiList() {
        val tracker = RecentlySpentOutpoints()
        tracker.record(listOf(spent), nowMs = 1_000L)
        assertTrue(tracker.filter(listOf(remaining), nowMs = 2_000L).contains(remaining))
        val restored = tracker.filter(listOf(spent, remaining), nowMs = 3_000L)
        assertEquals(setOf(spent.txid, remaining.txid), restored.map { it.txid }.toSet())
    }

    @Test
    fun expiredSpentOutpointsCanBeSelectedAgain() {
        val tracker = RecentlySpentOutpoints(ttlMs = 1_000L)
        tracker.record(listOf(spent), nowMs = 1_000L)
        val available = tracker.filter(listOf(spent, remaining), nowMs = 2_000L)
        assertEquals(setOf(spent.txid, remaining.txid), available.map { it.txid }.toSet())
    }
}
