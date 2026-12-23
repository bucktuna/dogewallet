package app.dogewallet.core.network

import app.dogewallet.core.BlockCypherPaging
import app.dogewallet.core.ExplorerHistory
import app.dogewallet.core.ExplorerUtxo
import app.dogewallet.core.Utxo
import com.google.gson.JsonArray
import com.google.gson.JsonObject
import com.google.gson.JsonParser
import java.time.Instant

class BlockCypherClient(
    private val baseUrl: String,
    private val transport: HttpTransport,
) : DogecoinNetworkClient {
    override fun getBalance(address: String): WalletBalance {
        val json = JsonParser.parseString(transport.get("$baseUrl/addrs/$address/balance")).asJsonObject
        val confirmed = json.long("balance")
        val unconfirmed = json.long("unconfirmed_balance")
        app.dogewallet.core.Amount.requireMoneyRange(confirmed)
        return WalletBalance(
            confirmedKoinu = confirmed,
            unconfirmedKoinu = unconfirmed,
        )
    }

    override fun getUtxos(address: String): List<Utxo> {
        val utxos = mutableListOf<Utxo>()
        var before: Int? = null
        var previousLowest: Int? = null
        var pagesFetched = 0
        while (pagesFetched < BlockCypherPaging.MAX_PAGES) {
            val beforeQuery = before?.let { "&before=$it" }.orEmpty()
            val json = JsonParser.parseString(
                transport.get("$baseUrl/addrs/$address?unspentOnly=true&limit=2000&includeScript=true$beforeQuery")
            ).asJsonObject
            pagesFetched += 1
            val refs = json.array("txrefs")
            for (element in refs) {
                val ref = element.asJsonObject
                if (ref.bool("spent")) continue
                if (!ref.has("confirmations") || ref.get("confirmations").isJsonNull) continue
                if (ref.int("confirmations") < 1) continue
                val utxo = Utxo(
                    txid = ref.string("tx_hash"),
                    vout = ref.int("tx_output_n"),
                    valueKoinu = ref.long("value"),
                    scriptPubKeyHex = ref.optString("script"),
                )
                app.dogewallet.core.CoinSelection.validateUtxo(utxo)
                utxos.add(utxo)
            }
            val lowest = BlockCypherPaging.lowestBlockHeight(refs)
            val next = BlockCypherPaging.nextBefore(
                hasMore = json.bool("hasMore"),
                pagesFetched = pagesFetched,
                lowestBlockHeight = lowest,
                previousLowest = previousLowest,
            ) ?: break
            previousLowest = lowest
            before = next
        }
        return ExplorerUtxo.dedupe(utxos)
    }

    override fun getAddressSummary(address: String): AddressSummary {
        val json = JsonParser.parseString(transport.get("$baseUrl/addrs/$address?limit=50")).asJsonObject
        val confirmed = json.long("balance")
        val unconfirmed = json.long("unconfirmed_balance")
        app.dogewallet.core.Amount.requireMoneyRange(confirmed)
        val balance = WalletBalance(
            confirmedKoinu = confirmed,
            unconfirmedKoinu = unconfirmed,
        )
        val history = ExplorerHistory.merge(
            historyItems(json.array("unconfirmed_txrefs"), unconfirmed = true),
            historyItems(json.array("txrefs"), unconfirmed = false),
        )
        return AddressSummary(balance, history)
    }

    override fun getHistory(address: String): List<HistoryItem> {
        val unconfirmed = mutableListOf<HistoryItem>()
        val confirmed = mutableListOf<HistoryItem>()
        var before: Int? = null
        var previousLowest: Int? = null
        var pagesFetched = 0
        while (pagesFetched < BlockCypherPaging.MAX_PAGES) {
            val beforeQuery = before?.let { "&before=$it" }.orEmpty()
            val json = JsonParser.parseString(transport.get("$baseUrl/addrs/$address?limit=50$beforeQuery")).asJsonObject
            pagesFetched += 1
            if (pagesFetched == 1) {
                unconfirmed.addAll(historyItems(json.array("unconfirmed_txrefs"), unconfirmed = true))
            }
            val refs = json.array("txrefs")
            confirmed.addAll(historyItems(refs, unconfirmed = false))
            val lowest = BlockCypherPaging.lowestBlockHeight(refs)
            val next = BlockCypherPaging.nextBefore(
                hasMore = json.bool("hasMore"),
                pagesFetched = pagesFetched,
                lowestBlockHeight = lowest,
                previousLowest = previousLowest,
            ) ?: break
            previousLowest = lowest
            before = next
        }
        return ExplorerHistory.merge(unconfirmed, confirmed)
    }

    private fun historyItems(array: JsonArray, unconfirmed: Boolean): List<HistoryItem> {
        data class Acc(
            val txid: String,
            var amountKoinu: Long,
            var confirmations: Int,
            var timestampEpochSeconds: Long?,
        )
        val byTxid = linkedMapOf<String, Acc>()
        for (element in array) {
            val ref = element.asJsonObject
            val txid = ref.string("tx_hash")
            val key = txid.lowercase()
            val inputN = if (ref.has("tx_input_n")) ref.int("tx_input_n") else -1
            val incoming = inputN < 0
            val value = ref.long("value")
            app.dogewallet.core.Amount.requireMoneyRange(value)
            val delta = if (incoming) value else app.dogewallet.core.Amount.subtract(0, value)
            val confirmations = if (unconfirmed) 0 else ref.int("confirmations")
            val confirmedAt = ref.optString("confirmed")
            val ts = confirmedAt?.let { runCatching { Instant.parse(it).epochSecond }.getOrNull() }
            val existing = byTxid[key]
            if (existing == null) {
                byTxid[key] = Acc(txid, delta, confirmations, ts)
            } else {
                existing.amountKoinu = app.dogewallet.core.Amount.add(existing.amountKoinu, delta)
                if (confirmations > existing.confirmations) {
                    existing.confirmations = confirmations
                }
                if (existing.timestampEpochSeconds == null) {
                    existing.timestampEpochSeconds = ts
                }
            }
        }
        return byTxid.values.map { acc ->
            HistoryItem(
                txid = acc.txid,
                amountKoinu = acc.amountKoinu,
                confirmations = acc.confirmations,
                timestampEpochSeconds = acc.timestampEpochSeconds,
                incoming = acc.amountKoinu >= 0,
            )
        }
    }

    override fun getRawTransactionHex(txid: String): String {
        require(app.dogewallet.core.Outpoint.isValidTxid(txid)) { "txid must be 32-byte hex" }
        val json = JsonParser.parseString(transport.get("$baseUrl/txs/$txid?includeHex=true")).asJsonObject
        return json.optString("hex") ?: error("previous transaction hex is missing")
    }

    override fun broadcast(rawTxHex: String): String {
        val localTxid = app.dogewallet.core.BroadcastTxid.fromRawHex(rawTxHex)
        return try {
            val body = JsonObject().apply { addProperty("tx", rawTxHex) }.toString()
            val json = JsonParser.parseString(transport.post("$baseUrl/txs/push", body, "application/json")).asJsonObject
            val tx = json.getAsJsonObject("tx")
            tx?.optString("hash")
                ?: json.optString("hash")
                ?: error("broadcast response missing txid")
        } catch (error: Exception) {
            if (app.dogewallet.core.BroadcastTxid.isAlreadyAccepted(error.message.orEmpty(), localTxid)) {
                localTxid
            } else {
                throw error
            }
        }
    }
}

internal fun JsonObject.long(key: String): Long = strictLong(key)
internal fun JsonObject.int(key: String): Int = strictInt(key)

internal fun JsonObject.strictLong(key: String): Long {
    require(has(key) && !get(key).isJsonNull) { "missing integer field $key" }
    return strictLong(get(key), key)
}

internal fun JsonObject.strictInt(key: String): Int {
    val value = strictLong(key)
    require(value in Int.MIN_VALUE.toLong()..Int.MAX_VALUE.toLong()) { "integer $key is out of range" }
    return value.toInt()
}

internal fun strictLong(element: com.google.gson.JsonElement, field: String): Long {
    require(element.isJsonPrimitive) { "expected an integer for $field" }
    val primitive = element.asJsonPrimitive
    require(!primitive.isBoolean) { "boolean is not a valid integer for $field" }
    require(primitive.isNumber) { "expected an integer for $field" }
    val text = primitive.asString
    require(text.matches(Regex("-?\\d+"))) { "expected an integer for $field" }
    return text.toLongOrNull() ?: error("integer $field is out of range")
}
internal fun JsonObject.bool(key: String): Boolean = has(key) && !get(key).isJsonNull && get(key).asBoolean
internal fun JsonObject.string(key: String): String = get(key).asString
internal fun JsonObject.optString(key: String): String? =
    if (has(key) && !get(key).isJsonNull) get(key).asString.takeIf { it.isNotBlank() } else null
internal fun JsonObject.array(key: String): JsonArray =
    if (has(key) && get(key).isJsonArray) getAsJsonArray(key) else JsonArray()
