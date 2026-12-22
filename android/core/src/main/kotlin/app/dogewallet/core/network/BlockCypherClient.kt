package app.dogewallet.core.network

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
        return WalletBalance(
            confirmedKoinu = json.long("balance"),
            unconfirmedKoinu = json.long("unconfirmed_balance"),
        )
    }

    override fun getUtxos(address: String): List<Utxo> {
        val json = JsonParser.parseString(
            transport.get("$baseUrl/addrs/$address?unspentOnly=true&limit=2000&includeScript=true")
        ).asJsonObject
        val refs = json.array("txrefs")
        val utxos = mutableListOf<Utxo>()
        for (element in refs) {
            val ref = element.asJsonObject
            if (ref.bool("spent")) continue
            utxos.add(
                Utxo(
                    txid = ref.string("tx_hash"),
                    vout = ref.int("tx_output_n"),
                    valueKoinu = ref.long("value"),
                    scriptPubKeyHex = ref.optString("script"),
                )
            )
        }
        return utxos
    }

    override fun getHistory(address: String): List<HistoryItem> {
        val json = JsonParser.parseString(transport.get("$baseUrl/addrs/$address?limit=50")).asJsonObject
        val items = mutableListOf<HistoryItem>()
        fun consume(array: JsonArray, unconfirmed: Boolean) {
            for (element in array) {
                val ref = element.asJsonObject
                val inputN = if (ref.has("tx_input_n")) ref.int("tx_input_n") else -1
                val incoming = inputN < 0
                val value = ref.long("value")
                val confirmed = ref.optString("confirmed")
                val ts = confirmed?.let { runCatching { Instant.parse(it).epochSecond }.getOrNull() }
                items.add(
                    HistoryItem(
                        txid = ref.string("tx_hash"),
                        amountKoinu = if (incoming) value else -value,
                        confirmations = if (unconfirmed) 0 else ref.int("confirmations"),
                        timestampEpochSeconds = ts,
                        incoming = incoming,
                    )
                )
            }
        }
        consume(json.array("unconfirmed_txrefs"), true)
        consume(json.array("txrefs"), false)
        return items.distinctBy { it.txid + ":" + it.incoming + ":" + it.amountKoinu }
    }

    override fun broadcast(rawTxHex: String): String {
        val body = JsonObject().apply { addProperty("tx", rawTxHex) }.toString()
        val json = JsonParser.parseString(transport.post("$baseUrl/txs/push", body, "application/json")).asJsonObject
        val tx = json.getAsJsonObject("tx")
        return tx?.optString("hash")
            ?: json.optString("hash")
            ?: error("broadcast response missing txid")
    }
}

internal fun JsonObject.long(key: String): Long = if (has(key) && !get(key).isJsonNull) get(key).asLong else 0L
internal fun JsonObject.int(key: String): Int = if (has(key) && !get(key).isJsonNull) get(key).asInt else 0
internal fun JsonObject.bool(key: String): Boolean = has(key) && !get(key).isJsonNull && get(key).asBoolean
internal fun JsonObject.string(key: String): String = get(key).asString
internal fun JsonObject.optString(key: String): String? =
    if (has(key) && !get(key).isJsonNull) get(key).asString.takeIf { it.isNotBlank() } else null
internal fun JsonObject.array(key: String): JsonArray =
    if (has(key) && get(key).isJsonArray) getAsJsonArray(key) else JsonArray()
