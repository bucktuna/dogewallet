import XCTest
@testable import DogewalletCore

final class RevealSessionTests: XCTestCase {
    func testRevealShowsPhraseAndStartsSixtySecondTimer() {
        let session = RevealSessionMachine.reveal("abandon about", now: 1_000)
        XCTAssertEqual(session.phrase, "abandon about")
        XCTAssertEqual(session.remainingSeconds(now: 1_000), 60)
        XCTAssertTrue(session.isRevealed)
    }

    func testManualHideClearsPhrase() {
        let revealed = RevealSessionMachine.reveal("abandon about", now: 1_000)
        let hidden = RevealSessionMachine.hide(revealed)
        XCTAssertNil(hidden.phrase)
        XCTAssertFalse(hidden.isRevealed)
    }

    func testDismissClearsPhrase() {
        let revealed = RevealSessionMachine.reveal("abandon about", now: 1_000)
        XCTAssertNil(RevealSessionMachine.dismiss(revealed).phrase)
    }

    func testBackgroundOrLockClearsPhrase() {
        let revealed = RevealSessionMachine.reveal("abandon about", now: 1_000)
        XCTAssertNil(RevealSessionMachine.backgroundOrLock(revealed).phrase)
    }

    func testTimeoutExpiresAfterSixtySeconds() {
        let revealed = RevealSessionMachine.reveal("abandon about", now: 1_000)
        let stillVisible = RevealSessionMachine.tick(revealed, now: 1_059)
        XCTAssertEqual(stillVisible.phrase, "abandon about")
        XCTAssertEqual(stillVisible.remainingSeconds(now: 1_059), 1)
        let expired = RevealSessionMachine.tick(revealed, now: 1_060)
        XCTAssertNil(expired.phrase)
        XCTAssertEqual(expired.remainingSeconds(now: 1_060), 0)
    }
}
