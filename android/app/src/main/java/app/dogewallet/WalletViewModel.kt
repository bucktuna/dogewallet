package app.dogewallet

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import app.dogewallet.core.Amount
import app.dogewallet.core.Bip39
import app.dogewallet.core.DogecoinAddress
import app.dogewallet.core.DogecoinNetwork
import app.dogewallet.core.SendPreview
import app.dogewallet.core.SignedTransaction
import app.dogewallet.core.SpendService
import app.dogewallet.core.WalletAccount
import app.dogewallet.core.WalletFactory
import app.dogewallet.core.network.HistoryItem
import app.dogewallet.core.network.NetworkClientFactory
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

data class WalletUiState(
    val hasWallet: Boolean = false,
    val network: DogecoinNetwork = DogecoinNetwork.MAINNET,
    val apiBaseUrl: String = DogecoinNetwork.MAINNET.defaultApiBaseUrl,
    val address: String = "",
    val balanceKoinu: Long = 0,
    val history: List<HistoryItem> = emptyList(),
    val refreshing: Boolean = false,
    val error: String? = null,
    val pendingMnemonic: String? = null,
    val revealedMnemonic: String? = null,
)

class WalletViewModel(application: Application) : AndroidViewModel(application) {
    private val store = SecureWalletStore(application)
    private var account: WalletAccount? = null

    private val _state = MutableStateFlow(
        WalletUiState(
            network = store.network(),
            apiBaseUrl = store.apiBaseUrl(store.network()),
        )
    )
    val state: StateFlow<WalletUiState> = _state

    init {
        restore()
    }

    fun restore() {
        val mnemonic = store.loadMnemonic() ?: return
        unlock(mnemonic)
        refresh()
    }

    fun beginCreate() {
        _state.update { it.copy(pendingMnemonic = WalletFactory.createNew(), error = null) }
    }

    fun confirmCreate() {
        val mnemonic = _state.value.pendingMnemonic ?: return
        store.saveMnemonic(mnemonic)
        _state.update { it.copy(pendingMnemonic = null) }
        unlock(mnemonic)
        refresh()
    }

    fun importMnemonic(raw: String) {
        val mnemonic = Bip39.normalize(raw)
        if (!Bip39.validate(mnemonic)) {
            _state.update { it.copy(error = "That recovery phrase is not valid.") }
            return
        }
        store.saveMnemonic(mnemonic)
        unlock(mnemonic)
        refresh()
    }

    fun setNetwork(network: DogecoinNetwork) {
        store.setNetwork(network)
        val mnemonic = account?.mnemonic
        _state.update {
            it.copy(
                network = network,
                apiBaseUrl = store.apiBaseUrl(network),
            )
        }
        if (mnemonic != null) {
            unlock(mnemonic)
            refresh()
        }
    }

    fun setApiBaseUrl(url: String) {
        val network = _state.value.network
        store.setApiBaseUrl(network, url)
        _state.update { it.copy(apiBaseUrl = store.apiBaseUrl(network)) }
        refresh()
    }

    fun refresh() {
        val current = account ?: return
        viewModelScope.launch {
            _state.update { it.copy(refreshing = true) }
            try {
                val client = NetworkClientFactory.create(_state.value.apiBaseUrl)
                val (balance, history) = withContext(Dispatchers.IO) {
                    client.getBalance(current.address) to client.getHistory(current.address)
                }
                _state.update {
                    it.copy(
                        balanceKoinu = balance.totalKoinu,
                        history = history,
                        refreshing = false,
                        error = null,
                    )
                }
            } catch (_: Exception) {
                _state.update { it.copy(refreshing = false, error = "Could not refresh from the Dogecoin API.") }
            }
        }
    }

    suspend fun previewSend(recipient: String, amountText: String, sendMax: Boolean): SendPreview {
        val current = account ?: error("Wallet is locked")
        val parsed = DogecoinAddress.parsePaymentUri(recipient, current.network)
        val client = NetworkClientFactory.create(_state.value.apiBaseUrl)
        val utxos = withContext(Dispatchers.IO) { client.getUtxos(current.address) }
        val amount = if (sendMax) null else Amount.parseDoge(amountText)
        return SpendService.preview(current, utxos, parsed.first, amount, sendMax)
    }

    suspend fun confirmSend(preview: SendPreview): SignedTransaction {
        val current = account ?: error("Wallet is locked")
        val signed = SpendService.sign(current, preview)
        val client = NetworkClientFactory.create(_state.value.apiBaseUrl)
        val txid = withContext(Dispatchers.IO) { client.broadcast(signed.rawHex) }
        refresh()
        return signed.copy(txid = txid)
    }

    fun revealMnemonic() {
        _state.update { it.copy(revealedMnemonic = account?.mnemonic) }
    }

    fun hideMnemonic() {
        _state.update { it.copy(revealedMnemonic = null) }
    }

    fun wipe() {
        account?.wipe()
        account = null
        store.clearMnemonic()
        _state.value = WalletUiState(
            network = store.network(),
            apiBaseUrl = store.apiBaseUrl(store.network()),
        )
    }

    fun clearError() {
        _state.update { it.copy(error = null) }
    }

    private fun unlock(mnemonic: String) {
        account = WalletFactory.accountFromMnemonic(mnemonic, _state.value.network)
        _state.update {
            it.copy(
                hasWallet = true,
                address = account?.address.orEmpty(),
                error = null,
            )
        }
    }
}
