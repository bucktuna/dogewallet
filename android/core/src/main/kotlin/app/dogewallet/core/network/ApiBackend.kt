package app.dogewallet.core.network

import app.dogewallet.core.DogecoinNetwork

/**
 * Default SoChain v3 backend, plus migration off the old BlockCypher defaults
 * so existing installs pick up SoChain without wiping the wallet.
 */
object ApiBackend {
    const val SOCHAIN_BASE_URL = "https://sochain.com/api/v3"
    const val LEGACY_BLOCKCYPHER_MAINNET = "https://api.blockcypher.com/v1/doge/main"
    const val LEGACY_BLOCKCYPHER_TESTNET = "https://api.blockcypher.com/v1/doge/test3"

    fun resolveStoredUrl(stored: String?, network: DogecoinNetwork): String {
        val trimmed = stored?.trim().orEmpty()
        if (trimmed.isEmpty()) return network.defaultApiBaseUrl
        val https = runCatching { ApiUrl.requireHttps(trimmed) }.getOrDefault(network.defaultApiBaseUrl)
        return if (isLegacyDefaultBlockCypher(https)) SOCHAIN_BASE_URL else https
    }

    fun isLegacyDefaultBlockCypher(url: String): Boolean {
        val normalized = url.trim().trimEnd('/')
        return normalized.equals(LEGACY_BLOCKCYPHER_MAINNET, ignoreCase = true) ||
            normalized.equals(LEGACY_BLOCKCYPHER_TESTNET, ignoreCase = true)
    }

    fun isSoChain(url: String): Boolean = url.contains("sochain.com", ignoreCase = true)

    fun isBlockCypher(url: String): Boolean =
        url.contains("blockcypher.com", ignoreCase = true) || url.contains("/v1/doge/")
}
