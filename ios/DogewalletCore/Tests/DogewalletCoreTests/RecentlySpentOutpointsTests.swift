import XCTest
@testable import DogewalletCore

final class RecentlySpentOutpointsTests: XCTestCase {
    private let spent = UTXO(txid: String(repeating: "aa", count: 32), vout: 0, valueKoinu: 3_000_000_000)
    private let remaining = UTXO(txid: String(repeating: "bb", count: 32), vout: 1, valueKoinu: 2_000_000_000)

    func testRecentlySpentOutpointsAreFilteredFromCoinSelection() throws {
        let tracker = RecentlySpentOutpoints(ttl: 15 * 60)
        let start = Date(timeIntervalSince1970: 1_000)
        tracker.record([spent], now: start)
        let available = tracker.filter([spent, remaining], now: start.addingTimeInterval(1))
        XCTAssertEqual(available, [remaining])
        let plan = try CoinSelection.plan(utxos: available, amountKoinu: 500_000_000, sendMax: false)
        XCTAssertEqual(plan.selected.map(\.txid), [remaining.txid])
    }

    func testSpentOutpointsAreForgottenWhenTheyDisappearFromTheAPIList() {
        let tracker = RecentlySpentOutpoints()
        let start = Date(timeIntervalSince1970: 1_000)
        tracker.record([spent], now: start)
        XCTAssertEqual(tracker.filter([remaining], now: start.addingTimeInterval(1)), [remaining])
        let restored = tracker.filter([spent, remaining], now: start.addingTimeInterval(2))
        XCTAssertEqual(Set(restored.map(\.txid)), Set([spent.txid, remaining.txid]))
    }

    func testExpiredSpentOutpointsCanBeSelectedAgain() {
        let tracker = RecentlySpentOutpoints(ttl: 1)
        let start = Date(timeIntervalSince1970: 1_000)
        tracker.record([spent], now: start)
        let available = tracker.filter([spent, remaining], now: start.addingTimeInterval(1))
        XCTAssertEqual(Set(available.map(\.txid)), Set([spent.txid, remaining.txid]))
    }
}
