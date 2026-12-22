import Foundation
import SwiftUI
import DogewalletCore

@MainActor
final class AppModel: ObservableObject {
    @Published var hasWallet = false
    @Published var network: DogecoinNetwork = .mainnet
    @Published var apiBaseURL: String = DogecoinNetwork.mainnet.defaultAPIBaseURL
    @Published var address: String = ""
    @Published var balanceKoinu: Int64 = 0
    @Published var history: [HistoryItem] = []
    @Published var isRefreshing = false
    @Published var errorMessage: String?
    @Published var pendingMnemonic: String?
    @Published var revealedMnemonic: String?

    private var account: WalletAccount?
    private let defaults = UserDefaults.standard

    init() {
        if let raw = defaults.string(forKey: "network"), let stored = DogecoinNetwork(rawValue: raw) {
            network = stored
        }
        apiBaseURL = defaults.string(forKey: apiKey(for: network)) ?? network.defaultAPIBaseURL
        restore()
    }

    func restore() {
        do {
            guard let mnemonic = try KeychainStore.loadMnemonic() else {
                hasWallet = false
                return
            }
            try unlock(mnemonic: mnemonic)
        } catch {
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
    }

    func importMnemonic(_ mnemonic: String) throws {
        let normalized = Bip39.normalize(mnemonic)
        guard Bip39.validate(normalized) else { throw WalletError.invalidMnemonic }
        try KeychainStore.saveMnemonic(normalized)
        try unlock(mnemonic: normalized)
    }

    func setNetwork(_ newNetwork: DogecoinNetwork) {
        network = newNetwork
        defaults.set(newNetwork.rawValue, forKey: "network")
        apiBaseURL = defaults.string(forKey: apiKey(for: newNetwork)) ?? newNetwork.defaultAPIBaseURL
        if let mnemonic = account?.mnemonic {
            try? unlock(mnemonic: mnemonic)
        }
        Task { await refresh() }
    }

    func setAPIBaseURL(_ url: String) {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        apiBaseURL = trimmed.isEmpty ? network.defaultAPIBaseURL : trimmed
        defaults.set(apiBaseURL, forKey: apiKey(for: network))
        Task { await refresh() }
    }

    func refresh() async {
        guard let account else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let client = NetworkClientFactory.create(baseURL: apiBaseURL)
        do {
            async let balance = client.getBalance(address: account.address)
            async let history = client.getHistory(address: account.address)
            let loadedBalance = try await balance
            let loadedHistory = try await history
            balanceKoinu = loadedBalance.totalKoinu
            self.history = loadedHistory
            errorMessage = nil
        } catch {
            errorMessage = "Could not refresh from the Dogecoin API."
        }
    }

    func previewSend(recipient: String, amountText: String, sendMax: Bool) async throws -> SendPreview {
        guard let account else { throw WalletError.invalidMnemonic }
        let client = NetworkClientFactory.create(baseURL: apiBaseURL)
        let utxos = try await client.getUTXOs(address: account.address)
        let amount = sendMax ? nil : try Amount.parseDoge(amountText)
        return try SpendService.preview(
            account: account,
            utxos: utxos,
            recipient: recipient,
            amountKoinu: amount,
            sendMax: sendMax
        )
    }

    func confirmSend(_ preview: SendPreview) async throws -> SignedTransaction {
        guard let account else { throw WalletError.invalidMnemonic }
        let signed = try SpendService.sign(account: account, preview: preview)
        let client = NetworkClientFactory.create(baseURL: apiBaseURL)
        let txid = try await client.broadcast(rawTxHex: signed.rawHex)
        await refresh()
        return SignedTransaction(rawHex: signed.rawHex, txid: txid, feeKoinu: signed.feeKoinu, sizeBytes: signed.sizeBytes)
    }

    func revealMnemonic() async throws {
        try await BiometricGate.authenticate(reason: "Reveal your Dogewallet recovery phrase")
        revealedMnemonic = account?.mnemonic
    }

    func hideMnemonic() {
        revealedMnemonic = nil
    }

    func wipe() {
        account?.wipe()
        account = nil
        KeychainStore.deleteMnemonic()
        hasWallet = false
        address = ""
        balanceKoinu = 0
        history = []
        pendingMnemonic = nil
        revealedMnemonic = nil
    }

    private func unlock(mnemonic: String) throws {
        account = try WalletFactory.account(from: mnemonic, network: network)
        address = account?.address ?? ""
        hasWallet = true
    }

    private func apiKey(for network: DogecoinNetwork) -> String {
        "apiBaseURL.\(network.rawValue)"
    }
}
