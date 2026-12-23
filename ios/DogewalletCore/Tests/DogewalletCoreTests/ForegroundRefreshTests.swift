import XCTest
@testable import DogewalletCore

final class ForegroundRefreshTests: XCTestCase {
    func testIntervalIsFifteenSecondsWithTwoMinuteBackoffCap() {
        XCTAssertEqual(ForegroundRefresh.intervalNanoseconds, 15_000_000_000)
        XCTAssertEqual(ForegroundRefresh.resumeThrottle, 5)
        XCTAssertEqual(ForegroundRefresh.maxIntervalNanoseconds, 120_000_000_000)
    }

    func testResumeRefreshIsSkippedWhenARefreshRanWithinFiveSeconds() {
        let now = Date(timeIntervalSince1970: 10)
        XCTAssertTrue(ForegroundRefresh.shouldRefreshOnResume(lastRefreshAt: nil, now: now))
        XCTAssertFalse(
            ForegroundRefresh.shouldRefreshOnResume(
                lastRefreshAt: Date(timeIntervalSince1970: 8),
                now: Date(timeIntervalSince1970: 12.999)
            )
        )
        XCTAssertTrue(
            ForegroundRefresh.shouldRefreshOnResume(
                lastRefreshAt: Date(timeIntervalSince1970: 8),
                now: Date(timeIntervalSince1970: 13)
            )
        )
    }

    func testResumeRefreshRunsAfterFiveSecondsEvenWhenRateLimited() {
        XCTAssertFalse(
            ForegroundRefresh.shouldRefreshOnResume(
                lastRefreshAt: Date(timeIntervalSince1970: 8),
                now: Date(timeIntervalSince1970: 12.999),
                isRateLimited: true
            )
        )
        XCTAssertTrue(
            ForegroundRefresh.shouldRefreshOnResume(
                lastRefreshAt: Date(timeIntervalSince1970: 8),
                now: Date(timeIntervalSince1970: 13),
                isRateLimited: true
            )
        )
    }

    func testBackoffResetsOnUnlockResumeAndManualRefresh() {
        let status = BalanceSyncStatus()
        status.onRefreshFailure(rateLimited: true)
        XCTAssertEqual(status.intervalNanoseconds, 30_000_000_000)
        status.resetBackoff()
        XCTAssertEqual(status.intervalNanoseconds, 15_000_000_000)

        status.onRefreshFailure(rateLimited: true)
        status.onRefreshFailure(rateLimited: true)
        XCTAssertEqual(status.intervalNanoseconds, 60_000_000_000)
        status.resetBackoff()
        XCTAssertEqual(status.intervalNanoseconds, ForegroundRefresh.intervalNanoseconds)
    }

    func testRateLimitedAndLastSyncedAtFollowRefreshOutcomes() {
        let status = BalanceSyncStatus()
        XCTAssertNil(status.lastSyncedAt)
        XCTAssertFalse(status.isRateLimited)

        status.onRefreshFailure(rateLimited: true)
        XCTAssertTrue(status.isRateLimited)
        XCTAssertNil(status.lastSyncedAt)

        status.onRefreshFailure(rateLimited: false)
        XCTAssertTrue(status.isRateLimited)

        let synced = Date(timeIntervalSince1970: 1_700_000_000)
        status.onRefreshSuccess(now: synced)
        XCTAssertEqual(status.lastSyncedAt, synced)
        XCTAssertFalse(status.isRateLimited)
        XCTAssertEqual(status.intervalNanoseconds, 15_000_000_000)

        status.onRefreshFailure(rateLimited: true)
        status.onNetworkChange()
        XCTAssertFalse(status.isRateLimited)
        XCTAssertEqual(status.intervalNanoseconds, 15_000_000_000)
    }
}

final class BalanceFreshnessTests: XCTestCase {
    // 2023-11-14 13:49:12 UTC
    private let syncedAt = Date(timeIntervalSince1970: 1_699_969_752)
    private let utc = TimeZone(secondsFromGMT: 0)!
    private let us = Locale(identifier: "en_US")

    func testFreshnessLabelPrefersRefreshingThenRateLimitThenClockTime() {
        XCTAssertEqual(
            BalanceFreshness.label(isRefreshing: true, isRateLimited: true, lastSyncedAt: Date(timeIntervalSince1970: 1), now: Date(timeIntervalSince1970: 2), timeZone: utc, locale: us),
            "Refreshing..."
        )
        XCTAssertEqual(
            BalanceFreshness.label(isRefreshing: false, isRateLimited: true, lastSyncedAt: Date(timeIntervalSince1970: 1), now: Date(timeIntervalSince1970: 2), timeZone: utc, locale: us),
            "Waiting on API, retrying..."
        )
        XCTAssertNil(BalanceFreshness.label(isRefreshing: false, isRateLimited: false, lastSyncedAt: nil, now: Date(timeIntervalSince1970: 2), timeZone: utc, locale: us))
        XCTAssertEqual(
            BalanceFreshness.label(isRefreshing: false, isRateLimited: false, lastSyncedAt: syncedAt, now: syncedAt.addingTimeInterval(5), timeZone: utc, locale: us),
            "Updated 1:49:12 PM"
        )
        XCTAssertEqual(
            BalanceFreshness.label(isRefreshing: false, isRateLimited: false, lastSyncedAt: syncedAt, now: syncedAt.addingTimeInterval(3_600), timeZone: utc, locale: us),
            "Updated 1:49:12 PM"
        )
    }

    func testHTTP429BackoffDoublesUntilTwoMinutesThenResetsOnSuccess() {
        var interval = ForegroundRefresh.intervalNanoseconds
        interval = ForegroundRefresh.nextIntervalNanoseconds(current: interval, rateLimited: true)
        XCTAssertEqual(interval, 30_000_000_000)
        interval = ForegroundRefresh.nextIntervalNanoseconds(current: interval, rateLimited: true)
        XCTAssertEqual(interval, 60_000_000_000)
        interval = ForegroundRefresh.nextIntervalNanoseconds(current: interval, rateLimited: true)
        XCTAssertEqual(interval, 120_000_000_000)
        interval = ForegroundRefresh.nextIntervalNanoseconds(current: interval, rateLimited: true)
        XCTAssertEqual(interval, 120_000_000_000)
        interval = ForegroundRefresh.nextIntervalNanoseconds(current: interval, rateLimited: false)
        XCTAssertEqual(interval, 15_000_000_000)
    }
}

final class PendingOutgoingSendsTests: XCTestCase {
    private let pendingTxid = String(repeating: "aa", count: 32)
    private let otherTxid = String(repeating: "bb", count: 32)

    func testStaleAPIBalanceDoesNotSnapBackUpWhileSendIsUnindexed() {
        let tracker = PendingOutgoingSends()
        let start = Date(timeIntervalSince1970: 1_000)
        tracker.record(txid: pendingTxid, spentKoinu: 150_000_000, timestampEpochSeconds: 1_700_000_000, now: start)
        let merged = tracker.merge(
            apiBalanceKoinu: 1_000_000_000,
            apiHistory: [],
            now: start.addingTimeInterval(1)
        )
        XCTAssertEqual(merged.balanceKoinu, 850_000_000)
        XCTAssertEqual(merged.history.map(\.txid), [pendingTxid])
        XCTAssertEqual(merged.history.first?.amountKoinu, -150_000_000)
        XCTAssertTrue(tracker.hasUnindexed())
    }

    func testIndexedSendUsesAPIBalanceAndHistory() {
        let tracker = PendingOutgoingSends()
        let start = Date(timeIntervalSince1970: 1_000)
        tracker.record(txid: pendingTxid, spentKoinu: 150_000_000, timestampEpochSeconds: 1_700_000_000, now: start)
        let indexed = HistoryItem(
            txid: pendingTxid,
            amountKoinu: -150_000_000,
            confirmations: 0,
            timestampEpochSeconds: 1_700_000_010,
            incoming: false
        )
        let incoming = HistoryItem(
            txid: otherTxid,
            amountKoinu: 20_000_000,
            confirmations: 1,
            timestampEpochSeconds: 1_700_000_020,
            incoming: true
        )
        let merged = tracker.merge(
            apiBalanceKoinu: 870_000_000,
            apiHistory: [incoming, indexed],
            now: start.addingTimeInterval(1)
        )
        XCTAssertEqual(merged.balanceKoinu, 870_000_000)
        XCTAssertEqual(merged.history.map(\.txid), [otherTxid, pendingTxid])
        XCTAssertFalse(tracker.hasUnindexed())
    }

    func testLowerAPIBalanceStillSubtractsUnindexedSpend() {
        let tracker = PendingOutgoingSends()
        let start = Date(timeIntervalSince1970: 1_000)
        tracker.record(txid: pendingTxid, spentKoinu: 150_000_000, timestampEpochSeconds: 1_700_000_000, now: start)
        let merged = tracker.merge(
            apiBalanceKoinu: 840_000_000,
            apiHistory: [],
            now: start.addingTimeInterval(1)
        )
        XCTAssertEqual(merged.balanceKoinu, 690_000_000)
        XCTAssertEqual(merged.history.map(\.txid), [pendingTxid])
    }

    func testIncomingFundsAppearWhileOutgoingSendIsUnindexed() {
        let tracker = PendingOutgoingSends()
        let start = Date(timeIntervalSince1970: 1_000)
        tracker.record(txid: pendingTxid, spentKoinu: 150_000_000, timestampEpochSeconds: 1_700_000_000, now: start)
        let merged = tracker.merge(
            apiBalanceKoinu: 1_050_000_000,
            apiHistory: [],
            now: start.addingTimeInterval(1)
        )
        XCTAssertEqual(merged.balanceKoinu, 900_000_000)
        XCTAssertEqual(merged.history.map(\.txid), [pendingTxid])
    }

    func testSelfSendOptimisticSpendIsFeeOnly() {
        let preview = SendPreview(
            recipient: "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC",
            amountKoinu: 100_000_000,
            feeKoinu: 1_000_000,
            changeKoinu: 0,
            sendMax: true,
            plan: SpendPlan(
                selected: [],
                amountKoinu: 100_000_000,
                feeKoinu: 1_000_000,
                changeKoinu: 0,
                sendMax: true
            ),
            highFeeWarning: false
        )
        XCTAssertEqual(preview.spentKoinu(walletAddress: "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"), 1_000_000)
        XCTAssertEqual(preview.spentKoinu(walletAddress: "DDifferentAddress111111111111111111"), 101_000_000)
        XCTAssertTrue(preview.sendMax)
    }
}
