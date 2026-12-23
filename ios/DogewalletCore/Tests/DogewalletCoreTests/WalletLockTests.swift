import XCTest
@testable import DogewalletCore

final class WalletLockTests: XCTestCase {
    func testLockedOnLaunchWhenWalletExists() {
        let state = WalletLockMachine.launched(hasWallet: true)
        XCTAssertTrue(state.showsLockScreen)
        XCTAssertFalse(state.canUseWallet)
        XCTAssertFalse(WalletLockMachine.allowsSensitiveAction(state, freshAuthSucceeded: true))
    }

    func testUnlockedLaunchWhenNoWallet() {
        let state = WalletLockMachine.launched(hasWallet: false)
        XCTAssertFalse(state.showsLockScreen)
        XCTAssertFalse(state.hasWallet)
    }

    func testRelockedOnBackground() {
        var state = WalletLockMachine.launched(hasWallet: true)
        state = WalletLockMachine.authSucceeded(state)
        XCTAssertTrue(state.canUseWallet)
        state = WalletLockMachine.backgrounded(state)
        XCTAssertTrue(state.showsLockScreen)
        XCTAssertFalse(state.canUseWallet)
    }

    func testAuthSuccessUnlocks() {
        var state = WalletLockMachine.launched(hasWallet: true)
        state = WalletLockMachine.authSucceeded(state)
        XCTAssertTrue(state.canUseWallet)
        XCTAssertFalse(state.showsLockScreen)
    }

    func testFailedOrCancelledAuthBlocksSensitiveActions() {
        var state = WalletLockMachine.launched(hasWallet: true)
        state = WalletLockMachine.authSucceeded(state)
        state = WalletLockMachine.authFailed(state)
        XCTAssertTrue(state.locked)
        XCTAssertFalse(WalletLockMachine.allowsSensitiveAction(state, freshAuthSucceeded: false))
        XCTAssertFalse(WalletLockMachine.allowsSensitiveAction(WalletLockMachine.authSucceeded(WalletLockMachine.launched(hasWallet: true)), freshAuthSucceeded: false))
    }

    func testSensitiveActionsAllowedOnlyAfterFreshAuth() {
        let unlocked = WalletLockMachine.authSucceeded(WalletLockMachine.launched(hasWallet: true))
        XCTAssertTrue(WalletLockMachine.allowsSensitiveAction(unlocked, freshAuthSucceeded: true))
        XCTAssertFalse(WalletLockMachine.allowsSensitiveAction(unlocked, freshAuthSucceeded: false))
    }

    func testWipeClearsWallet() {
        let wiped = WalletLockMachine.wiped()
        XCTAssertFalse(wiped.hasWallet)
        XCTAssertFalse(wiped.showsLockScreen)
    }
}
