import Foundation
import SwiftUI
import DogewalletCore

@MainActor
final class AppModel: ObservableObject {
    @Published var hasWallet = false
    @Published var isLocked = false
    @Published var network: DogecoinNetwork = .mainnet
    @Published var apiBaseURL: String = DogecoinNetwork.mainnet.defaultAPIBaseURL
    @Published var address: String = ""
    @Published var balanceKoinu: Int64 = 0
    @Published var history: [HistoryItem] = []
    @Published var isRefreshing = false
    @Published var lastSyncedAt: Date?
    @Published var isRateLimited = false
    @Published var errorMessage: String?
    @Published var pendingMnemonic: String?
    @Published var sendDraftEpoch: UInt64 = 0
    @Published var isPreparingSend = false
    @Published var isSending = false
    @Published var sendConfirmation: SendConfirmation?
    @Published var savedAddresses: [SavedAddress] = SavedAddressStore.load()

    private var account: WalletAccount?
    private var lockState = WalletLockState.empty
    private var refreshGeneration: UInt64 = 0
    private var refreshTask: Task<Void, Never>?
    private let recentlySpent = RecentlySpentOutpoints()
    private let pendingOutgoing = PendingOutgoingSends()
    private var lastRefreshAt: Date?
    private let balanceSync = BalanceSyncStatus()
    private let defaults = UserDefaults.standard

    init() {
        if let raw = defaults.string(forKey: "network"), let stored = DogecoinNetwork(rawValue: raw) {
            network = stored
        }
        if let stored = defaults.string(forKey: apiKey(for: network)),
           let valid = try? ApiURL.requireHttps(stored) {
            apiBaseURL = valid
        } else {
            apiBaseURL = network.defaultAPIBaseURL
        }
        restore()
    }

    func restore() {
        let present = KeychainStore.hasMnemonic()
        apply(WalletLockMachine.launched(hasWallet: present))
        clearUnlockedSession()
    }

    func lockIfNeeded() {
        apply(WalletLockMachine.backgrounded(lockState))
        if lockState.locked {
            invalidateRefresh()
            clearUnlockedSession()
        }
    }

    func unlockApp() async {
        do {
            try await BiometricGate.authenticate(reason: "Unlock Dogewallet")
            guard let mnemonic = try KeychainStore.loadMnemonic() else {
                apply(WalletLockMachine.wiped())
                clearUnlockedSession()
                return
            }
            try unlock(mnemonic: mnemonic)
            apply(WalletLockMachine.authSucceeded(lockState))
            errorMessage = nil
            balanceSync.resetBackoff()
            await refresh()
        } catch {
            apply(WalletLockMachine.authFailed(lockState))
            errorMessage = error.localizedDescription
        }
    }

    func beginCreate() throws {
        pendingMnemonic = try WalletFactory.createNew()
    }

    func confirmCreate() throws {
        guard let mnemonic = pendingMnemonic else { return }
        try KeychainStore.saveMnemonic(mnemonic)
        pendingMnemonic = nil
        try unlock(mnemonic: mnemonic)
        apply(WalletLockMachine.walletCreated())
    }

    func importMnemonic(_ mnemonic: String) throws {
        let normalized = Bip39.normalize(mnemonic)
        guard Bip39.validate(normalized) else { throw WalletError.invalidMnemonic }
        try KeychainStore.saveMnemonic(normalized)
        try unlock(mnemonic: normalized)
        apply(WalletLockMachine.walletCreated())
    }

    func setNetwork(_ newNetwork: DogecoinNetwork) {
        guard lockState.canUseWallet else { return }
        let mnemonic = account?.mnemonic
        invalidateRefresh()
        recentlySpent.clear()
        pendingOutgoing.clear()
        sendConfirmation = nil
        account?.wipe()
        account = nil
        network = newNetwork
        defaults.set(newNetwork.rawValue, forKey: "network")
        if let stored = defaults.string(forKey: apiKey(for: newNetwork)),
           let valid = try? ApiURL.requireHttps(stored) {
            apiBaseURL = valid
        } else {
            apiBaseURL = newNetwork.defaultAPIBaseURL
        }
        clearWalletSurface()
        lastSyncedAt = nil
        isRateLimited = false
        balanceSync.onNetworkChange()
        sendDraftEpoch += 1
        if let mnemonic {
            try? unlock(mnemonic: mnemonic)
        }
        Task { await refresh() }
    }

    func setAPIBaseURL(_ url: String) async throws {
        try await requireFreshAuth(reason: "Confirm changing the Dogewallet API URL")
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        apiBaseURL = trimmed.isEmpty ? network.defaultAPIBaseURL : try ApiURL.requireHttps(trimmed)
        defaults.set(apiBaseURL, forKey: apiKey(for: network))
        balanceSync.onNetworkChange()
        isRateLimited = false
        await refresh()
    }

    var currentForegroundRefreshIntervalNanoseconds: UInt64 {
        balanceSync.intervalNanoseconds
    }

    func refresh(silent: Bool = false) async {
        guard lockState.canUseWallet, let account else { return }
        if !silent {
            balanceSync.resetBackoff()
        }
        refreshTask?.cancel()
        lastRefreshAt = Date()
        let generation = refreshGeneration
        let networkAtStart = network
        let address = account.address
        let api = apiBaseURL
        isRefreshing = true
        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let client = try NetworkClientFactory.create(baseURL: api)
                let summary = try await client.getAddressSummary(address: address)
                guard RefreshEpoch.accepts(
                    resultGeneration: generation,
                    currentGeneration: self.refreshGeneration,
                    resultNetwork: networkAtStart.rawValue,
                    currentNetwork: self.network.rawValue
                ) else { return }
                let merged = self.pendingOutgoing.merge(
                    apiBalanceKoinu: summary.balance.totalKoinu,
                    apiHistory: summary.history
                )
                let syncedAt = Date()
                self.balanceSync.onRefreshSuccess(now: syncedAt)
                self.balanceKoinu = merged.balanceKoinu
                self.history = merged.history
                self.lastSyncedAt = syncedAt
                self.isRateLimited = false
                self.errorMessage = nil
            } catch is CancellationError {
                return
            } catch {
                guard RefreshEpoch.accepts(
                    resultGeneration: generation,
                    currentGeneration: self.refreshGeneration,
                    resultNetwork: networkAtStart.rawValue,
                    currentNetwork: self.network.rawValue
                ) else { return }
                self.balanceSync.onRefreshFailure(
                    rateLimited: HTTPRateLimit.isRateLimited(error.localizedDescription)
                )
                self.isRateLimited = self.balanceSync.isRateLimited
                if !silent {
                    self.errorMessage = RefreshError.message(error)
                }
            }
        }
        refreshTask = task
        await task.value
        if RefreshEpoch.accepts(
            resultGeneration: generation,
            currentGeneration: refreshGeneration,
            resultNetwork: networkAtStart.rawValue,
            currentNetwork: network.rawValue
        ) {
            isRefreshing = false
        }
    }

    func previewSend(recipient: String, amountText: String, sendMax: Bool) async throws -> SendPreview {
        guard !isPreparingSend, !isSending else { throw WalletAppError.sendInProgress }
        guard lockState.canUseWallet, let account else { throw WalletAppError.locked }
        isPreparingSend = true
        defer { isPreparingSend = false }
        let client = try NetworkClientFactory.create(baseURL: apiBaseURL)
        let utxos = recentlySpent.filter(try await client.getUTXOs(address: account.address))
        let expectedScript = try UtxoVerifier.expectedP2PKHScript(account: account)
        for utxo in utxos {
            try UtxoVerifier.verifyReportedScript(utxo, expectedScript: expectedScript)
        }
        let amount = sendMax ? nil : try Amount.parseDoge(amountText)
        let preview = try SpendService.preview(
            account: account,
            utxos: utxos,
            recipient: recipient,
            amountKoinu: amount,
            sendMax: sendMax
        )
        let verifiedPrevTxHex = try await UtxoVerifier.verifySelected(preview.plan.selected, expectedScript: expectedScript) { txid in
            try await client.getRawTransactionHex(txid: txid)
        }
        return preview.attachingVerifiedPrevTxHex(verifiedPrevTxHex)
    }

    func confirmSend(_ preview: SendPreview) async throws -> SignedTransaction {
        guard !isSending else { throw WalletAppError.sendInProgress }
        isSending = true
        defer { isSending = false }
        try await requireFreshAuth(reason: "Confirm sending Dogecoin")
        guard lockState.canUseWallet, let account else { throw WalletAppError.locked }
        let client = try NetworkClientFactory.create(baseURL: apiBaseURL)
        try await UtxoVerifier.verifySelected(
            preview.plan.selected,
            expectedScript: try UtxoVerifier.expectedP2PKHScript(account: account)
        ) { txid in
            guard let hex = preview.verifiedPrevTxHex[txid.lowercased()] else {
                throw WalletError.unverifiedUtxo("Previous transaction hex is missing from the send preview.")
            }
            return hex
        }
        let signed = try SpendService.sign(account: account, preview: preview)
        let serverTxid = try await client.broadcast(rawTxHex: signed.rawHex)
        let localTxid = try BroadcastTxid.verifiedLocalTxid(serverTxid: serverTxid, localTxid: signed.txid)
        recentlySpent.record(preview.plan.selected)
        applyOptimisticSend(preview, walletAddress: account.address, txid: localTxid)
        lastRefreshAt = Date()
        invalidateRefresh()
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: HTTPRateLimit.postSendRefreshDelayNanoseconds)
            await self?.refresh()
        }
        return SignedTransaction(rawHex: signed.rawHex, txid: localTxid, feeKoinu: signed.feeKoinu, sizeBytes: signed.sizeBytes)
    }

    func refreshOnForegroundResume() async {
        balanceSync.resetBackoff()
        guard ForegroundRefresh.shouldRefreshOnResume(
            lastRefreshAt: lastRefreshAt,
            isRateLimited: balanceSync.isRateLimited
        ) else { return }
        await refresh(silent: true)
    }

    func clearSendConfirmation() {
        sendConfirmation = nil
    }

    func saveAddress(_ address: String, label: String) throws {
        let next = try SavedAddressBook.upsert(savedAddresses, address: address, label: label, network: network)
        try SavedAddressStore.save(next)
        savedAddresses = next
    }

    func removeSavedAddress(_ address: String) {
        let next = SavedAddressBook.remove(savedAddresses, address: address, network: network)
        try? SavedAddressStore.save(next)
        savedAddresses = next
    }

    private func applyOptimisticSend(_ preview: SendPreview, walletAddress: String, txid: String) {
        let spent = preview.spentKoinu(walletAddress: walletAddress)
        let timestamp = Int64(Date().timeIntervalSince1970)
        pendingOutgoing.record(txid: txid, spentKoinu: spent, timestampEpochSeconds: timestamp)
        let pending = HistoryItem(
            txid: txid,
            amountKoinu: -spent,
            confirmations: 0,
            timestampEpochSeconds: timestamp,
            incoming: false
        )
        history = [pending] + history.filter { $0.txid.lowercased() != txid.lowercased() }
        balanceKoinu = max(0, balanceKoinu - spent)
        errorMessage = nil
        sendConfirmation = SendConfirmation(amountKoinu: preview.amountKoinu, txid: txid)
    }

    func revealMnemonic() async throws -> String {
        try await requireFreshAuth(reason: "Reveal your Dogewallet recovery phrase")
        guard let mnemonic = account?.mnemonic else { throw WalletAppError.locked }
        return mnemonic
    }

    func wipe() async throws {
        try await requireFreshAuth(reason: "Confirm wiping this Dogewallet")
        invalidateRefresh()
        recentlySpent.clear()
        pendingOutgoing.clear()
        sendConfirmation = nil
        account?.wipe()
        account = nil
        KeychainStore.deleteMnemonic()
        SavedAddressStore.clear()
        savedAddresses = []
        apply(WalletLockMachine.wiped())
        clearUnlockedSession()
        pendingMnemonic = nil
        sendDraftEpoch += 1
    }

    private func requireFreshAuth(reason: String) async throws {
        guard lockState.canUseWallet else { throw WalletAppError.locked }
        try await BiometricGate.authenticate(reason: reason)
        guard WalletLockMachine.allowsSensitiveAction(lockState, freshAuthSucceeded: true) else {
            throw WalletAppError.locked
        }
    }

    private func unlock(mnemonic: String) throws {
        account?.wipe()
        account = try WalletFactory.account(from: mnemonic, network: network)
        address = account?.address ?? ""
        hasWallet = true
        isLocked = false
    }

    private func apply(_ state: WalletLockState) {
        lockState = state
        hasWallet = state.hasWallet
        isLocked = state.locked
    }

    private func invalidateRefresh() {
        refreshGeneration += 1
        refreshTask?.cancel()
        refreshTask = nil
        isRefreshing = false
    }

    private func clearWalletSurface() {
        address = ""
        balanceKoinu = 0
        history = []
        errorMessage = nil
        isRefreshing = false
        lastSyncedAt = nil
        isRateLimited = false
        sendConfirmation = nil
    }

    private func clearUnlockedSession() {
        lastRefreshAt = nil
        balanceSync.clearSession()
        account?.wipe()
        account = nil
        clearWalletSurface()
    }

    private func apiKey(for network: DogecoinNetwork) -> String {
        "apiBaseURL.\(network.rawValue)"
    }
}

struct SendConfirmation: Equatable {
    var amountKoinu: Int64
    var txid: String
}
