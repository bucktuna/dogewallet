package app.dogewallet

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import app.dogewallet.core.Amount
import app.dogewallet.core.BalanceSyncStatus
import app.dogewallet.core.Bip39
import app.dogewallet.core.BroadcastTxid
import app.dogewallet.core.DogecoinAddress
import app.dogewallet.core.DogecoinNetwork
import app.dogewallet.core.ForegroundRefresh
import app.dogewallet.core.PendingOutgoingSends
import app.dogewallet.core.RecentlySpentOutpoints
import app.dogewallet.core.RefreshEpoch
import app.dogewallet.core.RefreshError
import app.dogewallet.core.SavedAddress
import app.dogewallet.core.SavedAddressBook
import app.dogewallet.core.SendPreview
import app.dogewallet.core.SignedTransaction
import app.dogewallet.core.SpendService
import app.dogewallet.core.UtxoVerifier
import app.dogewallet.core.WalletAccount
import app.dogewallet.core.WalletFactory
import app.dogewallet.core.WalletLockMachine
import app.dogewallet.core.WalletLockState
import app.dogewallet.core.network.ApiUrl
import app.dogewallet.core.network.HistoryItem
import app.dogewallet.core.network.HttpRateLimit
import app.dogewallet.core.network.NetworkClientFactory
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

data class WalletUiState(
    val hasWallet: Boolean = false,
    val locked: Boolean = false,
    val network: DogecoinNetwork = DogecoinNetwork.MAINNET,
    val apiBaseUrl: String = DogecoinNetwork.MAINNET.defaultApiBaseUrl,
    val address: String = "",
    val balanceKoinu: Long = 0,
    val history: List<HistoryItem> = emptyList(),
    val refreshing: Boolean = false,
    val lastSyncedAtMs: Long? = null,
    val isRateLimited: Boolean = false,
    val error: String? = null,
    val pendingMnemonic: String? = null,
    val storageCorrupted: Boolean = false,
    val sendDraftEpoch: Long = 0,
    val isPreparingSend: Boolean = false,
    val isSending: Boolean = false,
    val sendConfirmation: SendConfirmation? = null,
    val savedAddresses: List<SavedAddress> = emptyList(),
)

data class SendConfirmation(
    val amountKoinu: Long,
    val txid: String,
)

class WalletViewModel(application: Application) : AndroidViewModel(application) {
    private val store = SecureWalletStore(application)
    private var account: WalletAccount? = null
    private var lockState = WalletLockState.empty
    private var refreshGeneration = 0L
    private var refreshJob: Job? = null
    private var preparingSend = false
    private var sending = false
    private val recentlySpent = RecentlySpentOutpoints()
    private val pendingOutgoing = PendingOutgoingSends()
    private var lastRefreshAtMs: Long? = null
    private val balanceSync = BalanceSyncStatus()

    private val _state = MutableStateFlow(
        WalletUiState(
            network = store.network(),
            apiBaseUrl = store.apiBaseUrl(store.network()),
            savedAddresses = SavedAddressBook.decode(store.savedAddressesJson()),
        )
    )
    val state: StateFlow<WalletUiState> = _state

    init {
        restore()
    }

    fun restore() {
        when (store.mnemonicStatus()) {
            MnemonicLoad.Missing -> {
                applyLock(WalletLockMachine.launched(false))
                clearUnlockedSession()
                _state.update { it.copy(storageCorrupted = false, error = null) }
            }
            is MnemonicLoad.Present -> {
                applyLock(WalletLockMachine.launched(true))
                clearUnlockedSession()
                _state.update { it.copy(storageCorrupted = false) }
            }
            MnemonicLoad.Corrupted -> {
                applyLock(WalletLockMachine.launched(true))
                clearUnlockedSession()
                _state.update {
                    it.copy(
                        storageCorrupted = true,
                        error = SecureWalletStore.CORRUPTION_MESSAGE,
                    )
                }
            }
        }
    }

    fun lockIfNeeded() {
        applyLock(WalletLockMachine.backgrounded(lockState))
        if (lockState.locked) {
            invalidateRefresh()
            clearUnlockedSession()
        }
    }

    fun unlockAfterAuth() {
        when (val status = store.mnemonicStatus()) {
            MnemonicLoad.Corrupted -> {
                applyLock(WalletLockMachine.authFailed(lockState))
                clearUnlockedSession()
                _state.update {
                    it.copy(
                        storageCorrupted = true,
                        error = SecureWalletStore.CORRUPTION_MESSAGE,
                    )
                }
            }
            MnemonicLoad.Missing -> {
                applyLock(WalletLockMachine.wiped())
                clearUnlockedSession()
                _state.update { it.copy(storageCorrupted = false) }
            }
            is MnemonicLoad.Present -> {
                unlock(status.mnemonic)
                applyLock(WalletLockMachine.authSucceeded(lockState))
                _state.update { it.copy(storageCorrupted = false) }
                balanceSync.resetBackoff()
                refresh()
            }
        }
    }

    fun noteAuthFailure(message: String) {
        applyLock(WalletLockMachine.authFailed(lockState))
        if (lockState.locked) {
            invalidateRefresh()
            clearUnlockedSession()
        }
        _state.update { it.copy(error = message) }
    }

    fun beginCreate() {
        _state.update { it.copy(pendingMnemonic = WalletFactory.createNew(), error = null) }
    }

    fun confirmCreate() {
        val mnemonic = _state.value.pendingMnemonic ?: return
        try {
            store.saveMnemonic(mnemonic)
        } catch (error: Exception) {
            _state.update { it.copy(error = error.message ?: "Could not save the wallet.") }
            return
        }
        _state.update { it.copy(pendingMnemonic = null) }
        unlock(mnemonic)
        applyLock(WalletLockMachine.walletCreated())
        refresh()
    }

    fun importMnemonic(raw: String) {
        val mnemonic = Bip39.normalize(raw)
        if (!Bip39.validate(mnemonic)) {
            _state.update { it.copy(error = "That recovery phrase is not valid.") }
            return
        }
        try {
            store.saveMnemonic(mnemonic)
        } catch (error: Exception) {
            _state.update { it.copy(error = error.message ?: "Could not save the wallet.") }
            return
        }
        unlock(mnemonic)
        applyLock(WalletLockMachine.walletCreated())
        refresh()
    }

    fun setNetwork(network: DogecoinNetwork) {
        if (!lockState.canUseWallet) return
        val mnemonic = account?.mnemonic
        invalidateRefresh()
        recentlySpent.clear()
        pendingOutgoing.clear()
        account?.wipe()
        account = null
        store.setNetwork(network)
        _state.update {
            it.copy(
                network = network,
                apiBaseUrl = store.apiBaseUrl(network),
                address = "",
                balanceKoinu = 0,
                history = emptyList(),
                refreshing = false,
                error = null,
                lastSyncedAtMs = null,
                isRateLimited = false,
                sendDraftEpoch = it.sendDraftEpoch + 1,
                sendConfirmation = null,
            )
        }
        balanceSync.onNetworkChange()
        if (mnemonic != null) {
            unlock(mnemonic)
            refresh()
        }
    }

    fun setApiBaseUrl(url: String) {
        if (!WalletLockMachine.allowsSensitiveAction(lockState, freshAuthSucceeded = true)) {
            _state.update { it.copy(error = "Unlock Dogewallet to continue.") }
            return
        }
        val network = _state.value.network
        val candidate = url.trim().ifBlank { network.defaultApiBaseUrl }
        ApiUrl.requireHttps(candidate)
        store.setApiBaseUrl(network, candidate)
        balanceSync.onNetworkChange()
        _state.update {
            it.copy(
                apiBaseUrl = store.apiBaseUrl(network),
                error = null,
                isRateLimited = false,
            )
        }
        refresh()
    }

    fun foregroundRefreshIntervalMs(): Long = balanceSync.intervalMs

    fun refresh(silent: Boolean = false) {
        if (!lockState.canUseWallet) return
        val current = account ?: return
        if (!silent) {
            balanceSync.resetBackoff()
        }
        refreshJob?.cancel()
        lastRefreshAtMs = System.currentTimeMillis()
        val generation = refreshGeneration
        val networkAtStart = _state.value.network
        val address = current.address
        val api = _state.value.apiBaseUrl
        refreshJob = viewModelScope.launch {
            _state.update { it.copy(refreshing = true) }
            try {
                val client = NetworkClientFactory.create(api, networkAtStart)
                val summary = withContext(Dispatchers.IO) {
                    client.getAddressSummary(address)
                }
                if (!RefreshEpoch.accepts(
                        generation,
                        refreshGeneration,
                        networkAtStart.name,
                        _state.value.network.name,
                    )
                ) {
                    return@launch
                }
                val merged = pendingOutgoing.merge(
                    apiBalanceKoinu = summary.balance.totalKoinu,
                    apiHistory = summary.history,
                )
                val syncedAt = System.currentTimeMillis()
                balanceSync.onRefreshSuccess(syncedAt)
                _state.update {
                    it.copy(
                        balanceKoinu = merged.balanceKoinu,
                        history = merged.history,
                        refreshing = false,
                        lastSyncedAtMs = syncedAt,
                        isRateLimited = false,
                        error = null,
                    )
                }
            } catch (error: Exception) {
                if (error is kotlinx.coroutines.CancellationException) throw error
                if (!RefreshEpoch.accepts(
                        generation,
                        refreshGeneration,
                        networkAtStart.name,
                        _state.value.network.name,
                    )
                ) {
                    return@launch
                }
                val rateLimited = isRateLimited(error)
                balanceSync.onRefreshFailure(rateLimited)
                _state.update {
                    it.copy(
                        refreshing = false,
                        isRateLimited = balanceSync.isRateLimited,
                        error = if (silent) it.error else RefreshError.message(error),
                    )
                }
            }
        }
    }

    suspend fun previewSend(recipient: String, amountText: String, sendMax: Boolean): SendPreview {
        if (preparingSend || sending) error("A send is already in progress.")
        if (!lockState.canUseWallet) error("Wallet is locked")
        val current = account ?: error("Wallet is locked")
        preparingSend = true
        _state.update { it.copy(isPreparingSend = true) }
        try {
            val parsed = DogecoinAddress.parsePaymentUri(recipient, current.network)
            val client = NetworkClientFactory.create(_state.value.apiBaseUrl, current.network)
            val expectedScript = UtxoVerifier.expectedP2PKHScript(current)
            return withContext(Dispatchers.IO) {
                val utxos = recentlySpent.filter(client.getUtxos(current.address))
                utxos.forEach { UtxoVerifier.verifyReportedScript(it, expectedScript) }
                val amount = if (sendMax) null else Amount.parseDoge(amountText)
                val built = SpendService.preview(current, utxos, parsed.first, amount, sendMax)
                val verifiedPrevTxHex = UtxoVerifier.verifySelected(built.plan.selected, expectedScript) { txid ->
                    client.getRawTransactionHex(txid)
                }
                built.copy(verifiedPrevTxHex = verifiedPrevTxHex)
            }
        } finally {
            preparingSend = false
            _state.update { it.copy(isPreparingSend = false) }
        }
    }

    suspend fun confirmSend(preview: SendPreview): SignedTransaction {
        if (sending) error("A send is already in progress.")
        if (!WalletLockMachine.allowsSensitiveAction(lockState, freshAuthSucceeded = true)) {
            error("Wallet is locked")
        }
        val current = account ?: error("Wallet is locked")
        sending = true
        _state.update { it.copy(isSending = true) }
        try {
            val client = NetworkClientFactory.create(_state.value.apiBaseUrl, current.network)
            val signed = withContext(Dispatchers.IO) {
                UtxoVerifier.verifySelected(
                    preview.plan.selected,
                    UtxoVerifier.expectedP2PKHScript(current),
                ) { txid ->
                    preview.verifiedPrevTxHex[txid.lowercase()]
                        ?: error("Previous transaction hex is missing from the send preview.")
                }
                SpendService.sign(current, preview)
            }
            val serverTxid = withContext(Dispatchers.IO) { client.broadcast(signed.rawHex) }
            val localTxid = BroadcastTxid.verifiedLocalTxid(serverTxid, signed.txid)
            recentlySpent.record(preview.plan.selected)
            applyOptimisticSend(current.address, preview, localTxid)
            lastRefreshAtMs = System.currentTimeMillis()
            invalidateRefresh()
            viewModelScope.launch {
                delay(HttpRateLimit.POST_SEND_REFRESH_DELAY_MS)
                refresh()
            }
            return signed.copy(txid = localTxid)
        } finally {
            sending = false
            _state.update { it.copy(isSending = false) }
        }
    }

    fun refreshOnForegroundResume() {
        balanceSync.resetBackoff()
        if (!ForegroundRefresh.shouldRefreshOnResume(
                lastRefreshAtMs,
                System.currentTimeMillis(),
                isRateLimited = balanceSync.isRateLimited,
            )
        ) {
            return
        }
        refresh(silent = true)
    }

    fun clearSendConfirmation() {
        _state.update { it.copy(sendConfirmation = null) }
    }

    fun saveAddress(address: String, label: String) {
        val next = SavedAddressBook.upsert(
            _state.value.savedAddresses,
            address,
            label,
            _state.value.network,
        )
        store.setSavedAddressesJson(SavedAddressBook.encode(next))
        _state.update { it.copy(savedAddresses = next) }
    }

    fun removeSavedAddress(address: String) {
        val next = SavedAddressBook.remove(_state.value.savedAddresses, address, _state.value.network)
        store.setSavedAddressesJson(SavedAddressBook.encode(next))
        _state.update { it.copy(savedAddresses = next) }
    }

    private fun applyOptimisticSend(walletAddress: String, preview: SendPreview, txid: String) {
        val spent = preview.spentKoinu(walletAddress)
        val timestamp = System.currentTimeMillis() / 1_000
        pendingOutgoing.record(txid, spent, timestamp)
        val pending = HistoryItem(
            txid = txid,
            amountKoinu = Amount.subtract(0, spent),
            confirmations = 0,
            timestampEpochSeconds = timestamp,
            incoming = false,
        )
        _state.update { current ->
            val withoutDuplicate = current.history.filterNot { it.txid.equals(txid, ignoreCase = true) }
            current.copy(
                balanceKoinu = (current.balanceKoinu - spent).coerceAtLeast(0),
                history = listOf(pending) + withoutDuplicate,
                error = null,
                sendConfirmation = SendConfirmation(preview.amountKoinu, txid),
            )
        }
    }

    fun revealMnemonic(): String? {
        if (!WalletLockMachine.allowsSensitiveAction(lockState, freshAuthSucceeded = true)) return null
        return account?.mnemonic
    }

    fun wipe() {
        if (!WalletLockMachine.allowsSensitiveAction(lockState, freshAuthSucceeded = true)) {
            _state.update { it.copy(error = "Unlock Dogewallet to continue.") }
            return
        }
        invalidateRefresh()
        recentlySpent.clear()
        pendingOutgoing.clear()
        account?.wipe()
        account = null
        try {
            store.clearMnemonic()
        } catch (error: Exception) {
            _state.update { it.copy(error = error.message ?: "Could not wipe the wallet.") }
            return
        }
        store.clearSavedAddresses()
        applyLock(WalletLockMachine.wiped())
        _state.value = WalletUiState(
            network = store.network(),
            apiBaseUrl = store.apiBaseUrl(store.network()),
            sendDraftEpoch = _state.value.sendDraftEpoch + 1,
        )
    }

    fun wipeCorruptedStore() {
        invalidateRefresh()
        recentlySpent.clear()
        pendingOutgoing.clear()
        account?.wipe()
        account = null
        try {
            store.clearMnemonic()
        } catch (error: Exception) {
            _state.update {
                it.copy(
                    storageCorrupted = true,
                    error = error.message ?: SecureWalletStore.CORRUPTION_MESSAGE,
                )
            }
            return
        }
        store.clearSavedAddresses()
        applyLock(WalletLockMachine.wiped())
        _state.value = WalletUiState(
            network = store.network(),
            apiBaseUrl = store.apiBaseUrl(store.network()),
        )
    }

    fun clearError() {
        _state.update { it.copy(error = null) }
    }

    private fun unlock(mnemonic: String) {
        account?.wipe()
        account = WalletFactory.accountFromMnemonic(mnemonic, _state.value.network)
        _state.update {
            it.copy(
                hasWallet = true,
                locked = false,
                address = account?.address.orEmpty(),
                error = null,
            )
        }
    }

    private fun applyLock(state: WalletLockState) {
        lockState = state
        _state.update {
            it.copy(
                hasWallet = state.hasWallet,
                locked = state.locked,
            )
        }
    }

    private fun invalidateRefresh() {
        refreshGeneration += 1
        refreshJob?.cancel()
        refreshJob = null
        _state.update { it.copy(refreshing = false) }
    }

    private fun isRateLimited(error: Throwable): Boolean {
        var current: Throwable? = error
        while (current != null) {
            if (HttpRateLimit.isRateLimited(current.message)) return true
            current = current.cause
        }
        return false
    }

    private fun clearUnlockedSession() {
        lastRefreshAtMs = null
        balanceSync.clearSession()
        account?.wipe()
        account = null
        _state.update {
            it.copy(
                address = "",
                balanceKoinu = 0,
                history = emptyList(),
                refreshing = false,
                lastSyncedAtMs = null,
                isRateLimited = false,
                sendConfirmation = null,
            )
        }
    }
}
