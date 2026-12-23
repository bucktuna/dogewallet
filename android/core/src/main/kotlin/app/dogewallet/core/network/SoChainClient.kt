package app.dogewallet.core.network

import app.dogewallet.core.Amount
import app.dogewallet.core.BroadcastTxid
import app.dogewallet.core.CoinSelection
import app.dogewallet.core.DogecoinNetwork
import app.dogewallet.core.ExplorerUtxo
import app.dogewallet.core.Outpoint
import app.dogewallet.core.Utxo
import com.google.gson.JsonObject
import com.google.gson.JsonParser

/**
 * SoChain v3 read client. Broadcast is delegated to BlockCypher because SoChain
 * retired `send_tx`. Mainnet BlockCypher 429/5xx falls back to Blockchair.
 */
class SoChainClient(
    private val baseUrl: String,
    private val network: DogecoinNetwork,
    private val transport: HttpTransport,
) : DogecoinNetworkClient {
    private val hexCache = object : LinkedHashMap<String, String>(16, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, String>?): Boolean =
            size > MAX_HEX_CACHE
    }
    private val cacheLock = Any()

    private val networkCode: String = if (network.isTestnet) "DOGETEST" else "DOGE"

    override fun getBalance(address: String): WalletBalance {
        val data = sochainData(transport.get("$baseUrl/balance/$networkCode/$address"))
        val confirmed = Amount.parseSignedDoge(data.decimal("confirmed"))
        val unconfirmed = Amount.parseSignedDoge(data.decimal("unconfirmed"))
        Amount.requireMoneyRange(confirmed)
        require(unconfirmed >= -Amount.MAX_MONEY_KOINU && unconfirmed <= Amount.MAX_MONEY_KOINU) {
            "amount is outside the valid money range"
        }
        return WalletBalance(confirmedKoinu = confirmed, unconfirmedKoinu = unconfirmed)
    }

    override fun getHistory(address: String): List<HistoryItem> {
        val data = sochainData(transport.get("$baseUrl/transactions/$networkCode/$address/1"))
        val items = mutableListOf<HistoryItem>()
        val seen = HashSet<String>()
        for (element in data.array("transactions")) {
            val tx = element.asJsonObject
            val txid = tx.string("hash")
            val key = txid.lowercase()
            if (!seen.add(key)) continue
            val amount = Amount.parseSignedDoge(tx.decimal("balance_change"))
            val block = tx.optLong("block")
            val confirmed = block != null && block > 0L
            items.add(
                HistoryItem(
                    txid = txid,
                    amountKoinu = amount,
                    confirmations = if (confirmed) 1 else 0,
                    timestampEpochSeconds = tx.optLong("time"),
                    incoming = amount >= 0,
                ),
            )
        }
        return items
    }

    override fun getAddressSummary(address: String): AddressSummary =
        AddressSummary(getBalance(address), getHistory(address))

    override fun getUtxos(address: String): List<Utxo> {
        val utxos = mutableListOf<Utxo>()
        for (page in 1..MAX_UTXO_PAGES) {
            val data = sochainData(transport.get("$baseUrl/unspent_outputs/$networkCode/$address/$page"))
            val outputs = data.array("outputs")
            if (outputs.size() == 0) break
            for (element in outputs) {
                val output = element.asJsonObject
                val txid = output.string("hash")
                output.optString("tx_hex")?.let { cacheHex(txid, it) }
                val block = output.optLong("block")
                if (block == null || block <= 0L) continue
                val value = Amount.parseSignedDoge(output.decimal("value"))
                Amount.requireMoneyRange(value)
                val utxo = Utxo(
                    txid = txid,
                    vout = output.int("index"),
                    valueKoinu = value,
                    scriptPubKeyHex = output.optString("script"),
                )
                CoinSelection.validateUtxo(utxo)
                utxos.add(utxo)
            }
        }
        return ExplorerUtxo.dedupe(utxos)
    }

    override fun getRawTransactionHex(txid: String): String {
        require(Outpoint.isValidTxid(txid)) { "txid must be 32-byte hex" }
        cachedHex(txid)?.let { return it }
        val sochainHex = runCatching {
            val data = sochainData(transport.get("$baseUrl/transaction/$networkCode/$txid"))
            data.optString("tx_hex")
        }.getOrNull()
        if (!sochainHex.isNullOrBlank()) {
            cacheHex(txid, sochainHex)
            return sochainHex
        }
        val json = JsonParser.parseString(
            transport.get("${blockCypherBase()}/txs/$txid?includeHex=true"),
        ).asJsonObject
        val hex = json.optString("hex") ?: error("previous transaction hex is missing")
        cacheHex(txid, hex)
        return hex
    }

    override fun broadcast(rawTxHex: String): String {
        val localTxid = BroadcastTxid.fromRawHex(rawTxHex)
        return try {
            broadcastBlockCypher(rawTxHex)
        } catch (error: Exception) {
            if (BroadcastTxid.isAlreadyAccepted(error.message.orEmpty(), localTxid)) {
                return localTxid
            }
            if (network.isTestnet || !shouldFallbackToBlockchair(error.message)) {
                throw error
            }
            try {
                broadcastBlockchair(rawTxHex)
            } catch (fallback: Exception) {
                if (BroadcastTxid.isAlreadyAccepted(fallback.message.orEmpty(), localTxid)) {
                    localTxid
                } else {
                    throw fallback
                }
            }
        }
    }

    private fun broadcastBlockCypher(rawTxHex: String): String {
        val body = JsonObject().apply { addProperty("tx", rawTxHex) }.toString()
        val json = JsonParser.parseString(
            transport.post("${blockCypherBase()}/txs/push", body, "application/json"),
        ).asJsonObject
        val tx = json.getAsJsonObject("tx")
        return tx?.optString("hash")
            ?: json.optString("hash")
            ?: error("broadcast response missing txid")
    }

    private fun broadcastBlockchair(rawTxHex: String): String {
        val body = JsonObject().apply { addProperty("data", rawTxHex) }.toString()
        val json = JsonParser.parseString(
            transport.post(BLOCKCHAIR_PUSH_URL, body, "application/json"),
        ).asJsonObject
        val data = if (json.has("data") && json.get("data").isJsonObject) {
            json.getAsJsonObject("data")
        } else {
            json
        }
        return data.optString("transaction_hash")
            ?: data.optString("hash")
            ?: error("broadcast response missing txid")
    }

    private fun blockCypherBase(): String =
        if (network.isTestnet) ApiBackend.LEGACY_BLOCKCYPHER_TESTNET else ApiBackend.LEGACY_BLOCKCYPHER_MAINNET

    private fun sochainData(body: String): JsonObject {
        val json = JsonParser.parseString(body).asJsonObject
        val status = json.optString("status")
        require(status == null || status.equals("success", ignoreCase = true)) {
            "SoChain request failed"
        }
        require(json.has("data") && json.get("data").isJsonObject) { "SoChain response missing data" }
        return json.getAsJsonObject("data")
    }

    private fun cacheHex(txid: String, hex: String) {
        val trimmed = hex.trim()
        if (trimmed.isEmpty()) return
        synchronized(cacheLock) {
            hexCache[txid.lowercase()] = trimmed
        }
    }

    private fun cachedHex(txid: String): String? = synchronized(cacheLock) {
        hexCache[txid.lowercase()]
    }

    companion object {
        const val MAX_UTXO_PAGES = 5
        const val MAX_HEX_CACHE = 256
        const val BLOCKCHAIR_PUSH_URL = "https://api.blockchair.com/dogecoin/push/transaction"

        fun shouldFallbackToBlockchair(message: String?): Boolean {
            val code = httpStatus(message) ?: return false
            return code == 429 || code in 500..599
        }

        fun httpStatus(message: String?): Int? {
            if (message.isNullOrBlank()) return null
            val match = Regex("^HTTP (\\d+)").find(message) ?: return null
            return match.groupValues[1].toIntOrNull()
        }
    }
}

private fun JsonObject.decimal(key: String): String {
    require(has(key) && !get(key).isJsonNull) { "missing decimal field $key" }
    val element = get(key)
    require(element.isJsonPrimitive) { "expected a decimal string for $key" }
    val primitive = element.asJsonPrimitive
    require(primitive.isString || primitive.isNumber) { "expected a decimal string for $key" }
    return primitive.asString
}

private fun JsonObject.optLong(key: String): Long? {
    if (!has(key) || get(key).isJsonNull) return null
    return strictLong(get(key), key)
}
