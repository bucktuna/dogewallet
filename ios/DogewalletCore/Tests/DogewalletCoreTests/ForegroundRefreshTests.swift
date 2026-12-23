import XCTest
@testable import DogewalletCore

final class ForegroundRefreshTests: XCTestCase {
    func testIntervalIsInsideTheFortyFiveToSixtySecondWindow() {
        XCTAssertGreaterThanOrEqual(ForegroundRefresh.intervalNanoseconds, 45_000_000_000)
        XCTAssertLessThanOrEqual(ForegroundRefresh.intervalNanoseconds, 60_000_000_000)
        XCTAssertEqual(ForegroundRefresh.intervalNanoseconds, 50_000_000_000)
        XCTAssertEqual(ForegroundRefresh.resumeThrottle, 5)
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
            displayedBalanceKoinu: 850_000_000,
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
            displayedBalanceKoinu: 850_000_000,
            now: start.addingTimeInterval(1)
        )
        XCTAssertEqual(merged.balanceKoinu, 870_000_000)
        XCTAssertEqual(merged.history.map(\.txid), [otherTxid, pendingTxid])
        XCTAssertFalse(tracker.hasUnindexed())
    }

    func testLowerAPIBalanceIsAcceptedEvenBeforeIndex() {
        let tracker = PendingOutgoingSends()
        let start = Date(timeIntervalSince1970: 1_000)
        tracker.record(txid: pendingTxid, spentKoinu: 150_000_000, timestampEpochSeconds: 1_700_000_000, now: start)
        let merged = tracker.merge(
            apiBalanceKoinu: 840_000_000,
            apiHistory: [],
            displayedBalanceKoinu: 850_000_000,
            now: start.addingTimeInterval(1)
        )
        XCTAssertEqual(merged.balanceKoinu, 840_000_000)
        XCTAssertEqual(merged.history.map(\.txid), [pendingTxid])
    }
}
