package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class WalletLockTest {
    @Test
    fun lockedOnLaunchWhenWalletExists() {
        val state = WalletLockMachine.launched(hasWallet = true)
        assertTrue(state.showsLockScreen)
        assertFalse(state.canUseWallet)
        assertFalse(WalletLockMachine.allowsSensitiveAction(state, freshAuthSucceeded = true))
    }

    @Test
    fun unlockedLaunchWhenNoWallet() {
        val state = WalletLockMachine.launched(hasWallet = false)
        assertFalse(state.showsLockScreen)
        assertFalse(state.hasWallet)
    }

    @Test
    fun relockedOnBackground() {
        var state = WalletLockMachine.launched(hasWallet = true)
        state = WalletLockMachine.authSucceeded(state)
        assertTrue(state.canUseWallet)
        state = WalletLockMachine.backgrounded(state)
        assertTrue(state.showsLockScreen)
        assertFalse(state.canUseWallet)
    }

    @Test
    fun authSuccessUnlocks() {
        var state = WalletLockMachine.launched(hasWallet = true)
        state = WalletLockMachine.authSucceeded(state)
        assertTrue(state.canUseWallet)
        assertFalse(state.showsLockScreen)
    }

    @Test
    fun failedOrCancelledAuthBlocksSensitiveActions() {
        var state = WalletLockMachine.launched(hasWallet = true)
        state = WalletLockMachine.authSucceeded(state)
        state = WalletLockMachine.authFailed(state)
        assertTrue(state.locked)
        assertFalse(WalletLockMachine.allowsSensitiveAction(state, freshAuthSucceeded = false))
        val unlocked = WalletLockMachine.authSucceeded(WalletLockMachine.launched(hasWallet = true))
        assertFalse(WalletLockMachine.allowsSensitiveAction(unlocked, freshAuthSucceeded = false))
    }

    @Test
    fun sensitiveActionsAllowedOnlyAfterFreshAuth() {
        val unlocked = WalletLockMachine.authSucceeded(WalletLockMachine.launched(hasWallet = true))
        assertTrue(WalletLockMachine.allowsSensitiveAction(unlocked, freshAuthSucceeded = true))
        assertFalse(WalletLockMachine.allowsSensitiveAction(unlocked, freshAuthSucceeded = false))
    }

    @Test
    fun wipeClearsWallet() {
        val wiped = WalletLockMachine.wiped()
        assertFalse(wiped.hasWallet)
        assertFalse(wiped.showsLockScreen)
    }
}
