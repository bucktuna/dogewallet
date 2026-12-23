package app.dogewallet.core

data class WalletLockState(
    val hasWallet: Boolean,
    val locked: Boolean,
    val lastAuthSucceeded: Boolean,
) {
    val showsLockScreen: Boolean get() = hasWallet && locked
    val canUseWallet: Boolean get() = hasWallet && !locked

    companion object {
        val empty = WalletLockState(hasWallet = false, locked = false, lastAuthSucceeded = false)
    }
}

object WalletLockMachine {
    fun launched(hasWallet: Boolean): WalletLockState =
        WalletLockState(hasWallet = hasWallet, locked = hasWallet, lastAuthSucceeded = false)

    fun backgrounded(state: WalletLockState): WalletLockState {
        if (!state.hasWallet) return state
        return WalletLockState(hasWallet = true, locked = true, lastAuthSucceeded = false)
    }

    fun authSucceeded(state: WalletLockState): WalletLockState {
        if (!state.hasWallet) return state
        return WalletLockState(hasWallet = true, locked = false, lastAuthSucceeded = true)
    }

    fun authFailed(state: WalletLockState): WalletLockState =
        WalletLockState(hasWallet = state.hasWallet, locked = state.hasWallet, lastAuthSucceeded = false)

    fun walletCreated(): WalletLockState =
        WalletLockState(hasWallet = true, locked = false, lastAuthSucceeded = true)

    fun wiped(): WalletLockState = WalletLockState.empty

    fun allowsSensitiveAction(state: WalletLockState, freshAuthSucceeded: Boolean): Boolean =
        state.canUseWallet && freshAuthSucceeded
}
