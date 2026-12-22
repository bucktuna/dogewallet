package app.dogewallet

import android.content.Context
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import app.dogewallet.core.DogecoinNetwork

class SecureWalletStore(context: Context) {
    private val masterKey = MasterKey.Builder(context)
        .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
        .build()

    private val prefs = EncryptedSharedPreferences.create(
        context,
        "dogewallet.secure",
        masterKey,
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
    )

    private val settings = context.getSharedPreferences("dogewallet.settings", Context.MODE_PRIVATE)

    fun saveMnemonic(mnemonic: String) {
        prefs.edit().putString(KEY_MNEMONIC, mnemonic).apply()
    }

    fun loadMnemonic(): String? = prefs.getString(KEY_MNEMONIC, null)

    fun clearMnemonic() {
        prefs.edit().remove(KEY_MNEMONIC).apply()
    }

    fun network(): DogecoinNetwork =
        if (settings.getString(KEY_NETWORK, "mainnet") == "testnet") DogecoinNetwork.TESTNET else DogecoinNetwork.MAINNET

    fun setNetwork(network: DogecoinNetwork) {
        settings.edit().putString(KEY_NETWORK, if (network.isTestnet) "testnet" else "mainnet").apply()
    }

    fun apiBaseUrl(network: DogecoinNetwork): String =
        settings.getString(apiKey(network), null)?.takeIf { it.isNotBlank() } ?: network.defaultApiBaseUrl

    fun setApiBaseUrl(network: DogecoinNetwork, url: String) {
        val value = url.trim().ifBlank { network.defaultApiBaseUrl }
        settings.edit().putString(apiKey(network), value).apply()
    }

    private fun apiKey(network: DogecoinNetwork) = "api.${if (network.isTestnet) "testnet" else "mainnet"}"

    companion object {
        private const val KEY_MNEMONIC = "mnemonic"
        private const val KEY_NETWORK = "network"
    }
}
