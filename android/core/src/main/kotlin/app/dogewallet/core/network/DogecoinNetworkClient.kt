package app.dogewallet.core.network

import app.dogewallet.core.DogecoinNetwork
import app.dogewallet.core.Utxo

data class WalletBalance(
    val confirmedKoinu: Long,
    val unconfirmedKoinu: Long,
) {
    val totalKoinu: Long get() = app.dogewallet.core.Amount.add(confirmedKoinu, unconfirmedKoinu)
}

data class HistoryItem(
    val txid: String,
    val amountKoinu: Long,
    val confirmations: Int,
    val timestampEpochSeconds: Long?,
    val incoming: Boolean,
)

data class AddressSummary(
    val balance: WalletBalance,
    val history: List<HistoryItem>,
)

interface HttpTransport {
    fun get(url: String): String
    fun post(url: String, body: String, contentType: String): String
}

interface DogecoinNetworkClient {
    fun getBalance(address: String): WalletBalance
    fun getUtxos(address: String): List<Utxo>
    fun getHistory(address: String): List<HistoryItem>
    fun getAddressSummary(address: String): AddressSummary =
        AddressSummary(getBalance(address), getHistory(address))
    fun getRawTransactionHex(txid: String): String
    fun broadcast(rawTxHex: String): String
}

class UrlConnectionTransport : HttpTransport {
    override fun get(url: String): String {
        return try {
            request(url, "GET", null, null)
        } catch (error: Exception) {
            if (!HttpRateLimit.isRateLimited(error.message)) throw error
            Thread.sleep(HttpRateLimit.GET_RETRY_DELAY_MS)
            request(url, "GET", null, null)
        }
    }

    override fun post(url: String, body: String, contentType: String): String =
        request(url, "POST", body, contentType)

    private fun request(url: String, method: String, body: String?, contentType: String?): String {
        val validated = ApiUrl.requireHttps(url)
        val connection = java.net.URI(validated).toURL().openConnection() as java.net.HttpURLConnection
        connection.instanceFollowRedirects = HttpRedirectPolicy.FOLLOW_REDIRECTS
        connection.requestMethod = method
        connection.connectTimeout = 20_000
        connection.readTimeout = 20_000
        connection.setRequestProperty("Accept", "application/json, text/plain, */*")
        connection.setRequestProperty("User-Agent", "BuckDogewallet/1.0")
        if (body != null) {
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", contentType ?: "text/plain")
            connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
        }
        val code = connection.responseCode
        val stream = if (code in 200..299) connection.inputStream else connection.errorStream
        val bytes = stream?.use {
            HttpResponseLimit.readBounded(it, connection.contentLengthLong)
        } ?: ByteArray(0)
        val text = bytes.toString(Charsets.UTF_8)
        if (HttpRedirectPolicy.isRedirect(code) || code !in 200..299) {
            throw IllegalStateException(HttpErrorBody.message(code, text))
        }
        return text
    }
}

object HttpRedirectPolicy {
    const val FOLLOW_REDIRECTS = false

    fun isRedirect(code: Int): Boolean = code in 300..399

    fun isSuccess(code: Int): Boolean = !FOLLOW_REDIRECTS && code in 200..299 && !isRedirect(code)
}

object NetworkClientFactory {
    fun create(
        baseUrl: String,
        network: DogecoinNetwork = DogecoinNetwork.MAINNET,
        transport: HttpTransport = UrlConnectionTransport(),
    ): DogecoinNetworkClient {
        val trimmed = ApiUrl.requireHttps(baseUrl)
        return when {
            ApiBackend.isSoChain(trimmed) -> SoChainClient(trimmed, network, transport)
            ApiBackend.isBlockCypher(trimmed) -> BlockCypherClient(trimmed, transport)
            else -> EsploraClient(trimmed, transport)
        }
    }
}
