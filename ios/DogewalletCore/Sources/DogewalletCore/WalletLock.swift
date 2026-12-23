import Foundation

public struct WalletLockState: Equatable, Sendable {
    public var hasWallet: Bool
    public var locked: Bool
    public var lastAuthSucceeded: Bool

    public init(hasWallet: Bool, locked: Bool, lastAuthSucceeded: Bool) {
        self.hasWallet = hasWallet
        self.locked = locked
        self.lastAuthSucceeded = lastAuthSucceeded
    }

    public static let empty = WalletLockState(hasWallet: false, locked: false, lastAuthSucceeded: false)

    public var showsLockScreen: Bool { hasWallet && locked }
    public var canUseWallet: Bool { hasWallet && !locked }
}

public enum WalletLockMachine {
    public static func launched(hasWallet: Bool) -> WalletLockState {
        WalletLockState(hasWallet: hasWallet, locked: hasWallet, lastAuthSucceeded: false)
    }

    public static func backgrounded(_ state: WalletLockState) -> WalletLockState {
        guard state.hasWallet else { return state }
        return WalletLockState(hasWallet: true, locked: true, lastAuthSucceeded: false)
    }

    public static func authSucceeded(_ state: WalletLockState) -> WalletLockState {
        guard state.hasWallet else { return state }
        return WalletLockState(hasWallet: true, locked: false, lastAuthSucceeded: true)
    }

    public static func authFailed(_ state: WalletLockState) -> WalletLockState {
        WalletLockState(hasWallet: state.hasWallet, locked: state.hasWallet, lastAuthSucceeded: false)
    }

    public static func walletCreated() -> WalletLockState {
        WalletLockState(hasWallet: true, locked: false, lastAuthSucceeded: true)
    }

    public static func wiped() -> WalletLockState {
        .empty
    }

    public static func allowsSensitiveAction(_ state: WalletLockState, freshAuthSucceeded: Bool) -> Bool {
        state.canUseWallet && freshAuthSucceeded
    }
}
