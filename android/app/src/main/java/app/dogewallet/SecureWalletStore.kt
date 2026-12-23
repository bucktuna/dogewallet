package app.dogewallet

import android.content.Context
import android.util.Base64
import app.dogewallet.core.DogecoinNetwork
import app.dogewallet.core.network.ApiBackend
import app.dogewallet.core.network.ApiUrl
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties

sealed class MnemonicLoad {
    data object Missing : MnemonicLoad()
    data class Present(val mnemonic: String) : MnemonicLoad()
    data object Corrupted : MnemonicLoad()
}

class SecureWalletStore(context: Context) {
    private val prefs = context.getSharedPreferences("dogewallet.secure", Context.MODE_PRIVATE)
    private val settings = context.getSharedPreferences("dogewallet.settings", Context.MODE_PRIVATE)

    fun saveMnemonic(mnemonic: String) {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateKey())
        val iv = cipher.iv
        require(iv.size == IV_BYTES) { "Wallet encryption IV is invalid." }
        val ciphertext = cipher.doFinal(mnemonic.toByteArray(Charsets.UTF_8))
        val packed = iv + ciphertext
        val encoded = Base64.encodeToString(packed, Base64.NO_WRAP)
        if (!prefs.edit().putString(KEY_MNEMONIC, encoded).commit()) {
            error("Could not save the wallet.")
        }
    }

    fun loadMnemonic(): String? = when (val status = mnemonicStatus()) {
        is MnemonicLoad.Present -> status.mnemonic
        MnemonicLoad.Missing, MnemonicLoad.Corrupted -> null
    }

    fun mnemonicStatus(): MnemonicLoad {
        val encoded = prefs.getString(KEY_MNEMONIC, null)
        if (encoded.isNullOrBlank()) return MnemonicLoad.Missing
        return try {
            val mnemonic = decrypt(encoded)
            if (mnemonic.isBlank()) MnemonicLoad.Corrupted else MnemonicLoad.Present(mnemonic)
        } catch (_: Exception) {
            MnemonicLoad.Corrupted
        }
    }

    fun clearMnemonic() {
        if (!prefs.edit().remove(KEY_MNEMONIC).commit()) {
            error("Could not wipe the wallet.")
        }
        runCatching {
            val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
            if (keyStore.containsAlias(KEY_ALIAS)) {
                keyStore.deleteEntry(KEY_ALIAS)
            }
        }
    }

    fun network(): DogecoinNetwork =
        if (settings.getString(KEY_NETWORK, "mainnet") == "testnet") DogecoinNetwork.TESTNET else DogecoinNetwork.MAINNET

    fun setNetwork(network: DogecoinNetwork) {
        settings.edit().putString(KEY_NETWORK, if (network.isTestnet) "testnet" else "mainnet").apply()
    }

    fun apiBaseUrl(network: DogecoinNetwork): String {
        val stored = settings.getString(apiKey(network), null)
        return ApiBackend.resolveStoredUrl(stored, network)
    }

    fun setApiBaseUrl(network: DogecoinNetwork, url: String) {
        val candidate = url.trim().ifBlank { network.defaultApiBaseUrl }
        val validated = ApiUrl.requireHttps(candidate).let { https ->
            if (ApiBackend.isLegacyDefaultBlockCypher(https)) ApiBackend.SOCHAIN_BASE_URL else https
        }
        if (!settings.edit().putString(apiKey(network), validated).commit()) {
            error("Could not save the API URL.")
        }
    }

    fun savedAddressesJson(): String? = settings.getString(KEY_SAVED_ADDRESSES, null)

    fun setSavedAddressesJson(json: String) {
        if (!settings.edit().putString(KEY_SAVED_ADDRESSES, json).commit()) {
            error("Could not save the address.")
        }
    }

    fun clearSavedAddresses() {
        settings.edit().remove(KEY_SAVED_ADDRESSES).apply()
    }

    private fun decrypt(encoded: String): String {
        val packed = Base64.decode(encoded, Base64.NO_WRAP)
        require(packed.size > IV_BYTES) { "Wallet ciphertext is invalid." }
        val iv = packed.copyOfRange(0, IV_BYTES)
        val ciphertext = packed.copyOfRange(IV_BYTES, packed.size)
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, getOrCreateKey(), GCMParameterSpec(GCM_TAG_BITS, iv))
        val plaintext = cipher.doFinal(ciphertext)
        return try {
            plaintext.toString(Charsets.UTF_8)
        } finally {
            plaintext.fill(0)
        }
    }

    private fun getOrCreateKey(): SecretKey {
        val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        (keyStore.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setRandomizedEncryptionRequired(true)
                .build(),
        )
        return generator.generateKey()
    }

    private fun apiKey(network: DogecoinNetwork) = "api.${if (network.isTestnet) "testnet" else "mainnet"}"

    companion object {
        const val CORRUPTION_MESSAGE =
            "Wallet storage is corrupted or unreadable. Wipe this wallet and restore it from your recovery phrase."

        private const val KEY_MNEMONIC = "mnemonic"
        private const val KEY_NETWORK = "network"
        private const val KEY_SAVED_ADDRESSES = "savedAddresses"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "dogewallet.mnemonic.aes"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val IV_BYTES = 12
        private const val GCM_TAG_BITS = 128
    }
}
