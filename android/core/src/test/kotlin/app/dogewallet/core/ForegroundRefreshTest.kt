package app.dogewallet.core

import app.dogewallet.core.network.HistoryItem
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class ForegroundRefreshTest {
    @Test
    fun intervalIsInsideTheFortyFiveToSixtySecondWindow() {
        assertTrue(ForegroundRefresh.INTERVAL_MS in 45_000L..60_000L)
        assertEquals(50_000L, ForegroundRefresh.INTERVAL_MS)
        assertEquals(5_000L, ForegroundRefresh.RESUME_THROTTLE_MS)
        assertEquals(300_000L, ForegroundRefresh.MAX_INTERVAL_MS)
    }

    @Test
    fun resumeRefreshIsSkippedWhenARefreshRanWithinFiveSeconds() {
        assertTrue(ForegroundRefresh.shouldRefreshOnResume(null, 10_000L))
        assertFalse(ForegroundRefresh.shouldRefreshOnResume(8_000L, 12_999L))
        assertTrue(ForegroundRefresh.shouldRefreshOnResume(8_000L, 13_000L))
    }

    @Test
    fun resumeRefreshRunsAfterFiveSecondsEvenWhenRateLimited() {
        assertFalse(ForegroundRefresh.shouldRefreshOnResume(8_000L, 12_999L, isRateLimited = true))
        assertTrue(ForegroundRefresh.shouldRefreshOnResume(8_000L, 13_000L, isRateLimited = true))
    }

    @Test
    fun backoffResetsOnUnlockResumeAndManualRefresh() {
        val status = BalanceSyncStatus()
        status.onRefreshFailure(rateLimited = true)
        assertEquals(100_000L, status.intervalMs)
        status.resetBackoff()
        assertEquals(50_000L, status.intervalMs)

        status.onRefreshFailure(rateLimited = true)
        status.onRefreshFailure(rateLimited = true)
        assertEquals(200_000L, status.intervalMs)
        status.resetBackoff()
        assertEquals(ForegroundRefresh.INTERVAL_MS, status.intervalMs)
    }

    @Test
    fun rateLimitedAndLastSyncedAtFollowRefreshOutcomes() {
        val status = BalanceSyncStatus()
        assertEquals(null, status.lastSyncedAtMs)
        assertFalse(status.isRateLimited)

        status.onRefreshFailure(rateLimited = true)
        assertTrue(status.isRateLimited)
        assertEquals(null, status.lastSyncedAtMs)

        status.onRefreshFailure(rateLimited = false)
        assertTrue(status.isRateLimited)

        status.onRefreshSuccess(1_700_000_000_000L)
        assertEquals(1_700_000_000_000L, status.lastSyncedAtMs)
        assertFalse(status.isRateLimited)
        assertEquals(50_000L, status.intervalMs)

        status.onRefreshFailure(rateLimited = true)
        status.onNetworkChange()
        assertFalse(status.isRateLimited)
        assertEquals(50_000L, status.intervalMs)
    }
}

class BalanceFreshnessTest {
    @Test
    fun freshnessLabelPrefersRefreshingThenRateLimitThenRelativeTime() {
        assertEquals(
            "Refreshing...",
            BalanceFreshness.label(true, true, 1_000L, 2_000L),
        )
        assertEquals(
            "Waiting on API, retrying...",
            BalanceFreshness.label(false, true, 1_000L, 2_000L),
        )
        assertEquals(null, BalanceFreshness.label(false, false, null, 2_000L))
        assertEquals(
            "Updated just now",
            BalanceFreshness.label(false, false, 10_000L, 69_999L),
        )
        assertEquals(
            "Updated 1m ago",
            BalanceFreshness.label(false, false, 10_000L, 70_000L),
        )
        assertEquals(
            "Updated 2m ago",
            BalanceFreshness.label(false, false, 10_000L, 130_000L),
        )
        assertEquals(
            "Updated 59m ago",
            BalanceFreshness.label(false, false, 0L, 59 * 60_000L),
        )
        assertEquals(
            "Updated >1h ago",
            BalanceFreshness.label(false, false, 0L, 60 * 60_000L),
        )
    }

    @Test
    fun http429BackoffDoublesUntilFiveMinutesThenResetsOnSuccess() {
        var interval = ForegroundRefresh.INTERVAL_MS
        interval = ForegroundRefresh.nextIntervalMs(interval, rateLimited = true)
        assertEquals(100_000L, interval)
        interval = ForegroundRefresh.nextIntervalMs(interval, rateLimited = true)
        assertEquals(200_000L, interval)
        interval = ForegroundRefresh.nextIntervalMs(interval, rateLimited = true)
        assertEquals(300_000L, interval)
        interval = ForegroundRefresh.nextIntervalMs(interval, rateLimited = true)
        assertEquals(300_000L, interval)
        interval = ForegroundRefresh.nextIntervalMs(interval, rateLimited = false)
        assertEquals(50_000L, interval)
    }
}

class PendingOutgoingSendsTest {
    private val pendingTxid = "aa".repeat(32)
    private val otherTxid = "bb".repeat(32)

    @Test
    fun staleApiBalanceDoesNotSnapBackUpWhileSendIsUnindexed() {
        val tracker = PendingOutgoingSends()
        tracker.record(pendingTxid, spentKoinu = 150_000_000L, timestampEpochSeconds = 1_700_000_000L, nowMs = 1_000L)
        val merged = tracker.merge(
            apiBalanceKoinu = 1_000_000_000L,
            apiHistory = emptyList(),
            nowMs = 2_000L,
        )
        assertEquals(850_000_000L, merged.balanceKoinu)
        assertEquals(listOf(pendingTxid), merged.history.map { it.txid })
        assertEquals(-150_000_000L, merged.history.single().amountKoinu)
        assertTrue(tracker.hasUnindexed())
    }

    @Test
    fun indexedSendUsesApiBalanceAndHistory() {
        val tracker = PendingOutgoingSends()
        tracker.record(pendingTxid, spentKoinu = 150_000_000L, timestampEpochSeconds = 1_700_000_000L, nowMs = 1_000L)
        val indexed = HistoryItem(pendingTxid, -150_000_000L, 0, 1_700_000_010L, incoming = false)
        val incoming = HistoryItem(otherTxid, 20_000_000L, 1, 1_700_000_020L, incoming = true)
        val merged = tracker.merge(
            apiBalanceKoinu = 870_000_000L,
            apiHistory = listOf(incoming, indexed),
            nowMs = 2_000L,
        )
        assertEquals(870_000_000L, merged.balanceKoinu)
        assertEquals(listOf(otherTxid, pendingTxid), merged.history.map { it.txid })
        assertFalse(tracker.hasUnindexed())
    }

    @Test
    fun lowerApiBalanceStillSubtractsUnindexedSpend() {
        val tracker = PendingOutgoingSends()
        tracker.record(pendingTxid, spentKoinu = 150_000_000L, timestampEpochSeconds = 1_700_000_000L, nowMs = 1_000L)
        val merged = tracker.merge(
            apiBalanceKoinu = 840_000_000L,
            apiHistory = emptyList(),
            nowMs = 2_000L,
        )
        assertEquals(690_000_000L, merged.balanceKoinu)
        assertEquals(listOf(pendingTxid), merged.history.map { it.txid })
    }

    @Test
    fun incomingFundsAppearWhileOutgoingSendIsUnindexed() {
        val tracker = PendingOutgoingSends()
        tracker.record(pendingTxid, spentKoinu = 150_000_000L, timestampEpochSeconds = 1_700_000_000L, nowMs = 1_000L)
        val merged = tracker.merge(
            apiBalanceKoinu = 1_050_000_000L,
            apiHistory = emptyList(),
            nowMs = 2_000L,
        )
        assertEquals(900_000_000L, merged.balanceKoinu)
        assertEquals(listOf(pendingTxid), merged.history.map { it.txid })
    }

    @Test
    fun selfSendOptimisticSpendIsFeeOnly() {
        val preview = SendPreview(
            recipient = "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC",
            amountKoinu = 100_000_000L,
            feeKoinu = 1_000_000L,
            changeKoinu = 0,
            sendMax = true,
            plan = SpendPlan(
                selected = emptyList(),
                amountKoinu = 100_000_000L,
                feeKoinu = 1_000_000L,
                changeKoinu = 0,
                sendMax = true,
            ),
            highFeeWarning = false,
        )
        assertEquals(1_000_000L, preview.spentKoinu("DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"))
        assertEquals(101_000_000L, preview.spentKoinu("DDifferentAddress111111111111111111"))
        assertTrue(preview.sendMax)
    }
}
