package app.dogewallet.core.network

import app.dogewallet.core.Utxo
import com.google.gson.JsonArray
import com.google.gson.JsonObject
import com.google.gson.JsonParser

class EsploraClient(
    private val baseUrl: String,
    private val transport: HttpTransport,
) : DogecoinNetworkClient {
    override fun getBalance(address: String): WalletBalance {
        val json = JsonParser.parseString(transport.get("$baseUrl/address/$address")).asJsonObject
        val chain = json.obj("chain_stats")
        val mempool = json.obj("mempool_stats")
        val confirmed = chain.long("funded_txo_sum") - chain.long("spent_txo_sum")
        val unconfirmed = mempool.long("funded_txo_sum") - mempool.long("spent_txo_sum")
        return WalletBalance(confirmed, unconfirmed)
    }

    override fun getUtxos(address: String): List<Utxo> {
        val array = JsonParser.parseString(transport.get("$baseUrl/address/$address/utxo")).asJsonArray
        val utxos = mutableListOf<Utxo>()
        for (element in array) {
            val item = element.asJsonObject
            utxos.add(
                Utxo(
                    txid = item.string("txid"),
                    vout = item.int("vout"),
                    valueKoinu = item.long("value"),
                )
            )
        }
        return utxos
    }

    override fun getHistory(address: String): List<HistoryItem> {
        val confirmed = JsonParser.parseString(transport.get("$baseUrl/address/$address/txs")).asJsonArray
        val mempool = runCatching {
            JsonParser.parseString(transport.get("$baseUrl/address/$address/txs/mempool")).asJsonArray
        }.getOrElse { JsonArray() }
        val items = mutableListOf<HistoryItem>()
        fun consume(array: JsonArray) {
            for (element in array) {
                val tx = element.asJsonObject
                val txid = tx.string("txid")
                var delta = 0L
                for (vinEl in tx.array("vin")) {
                    val prev = vinEl.asJsonObject.getAsJsonObject("prevout") ?: continue
                    if (prev.optString("scriptpubkey_address") == address) {
                        delta -= prev.long("value")
                    }
                }
                for (voutEl in tx.array("vout")) {
                    val out = voutEl.asJsonObject
                    if (out.optString("scriptpubkey_address") == address) {
                        delta += out.long("value")
                    }
                }
                val status = tx.obj("status")
                val confirmedFlag = status.bool("confirmed")
                items.add(
                    HistoryItem(
                        txid = txid,
                        amountKoinu = delta,
                        confirmations = if (confirmedFlag) 1 else 0,
                        timestampEpochSeconds = if (status.has("block_time")) status.long("block_time") else null,
                        incoming = delta >= 0,
                    )
                )
            }
        }
        consume(mempool)
        consume(confirmed)
        return items
    }

    override fun broadcast(rawTxHex: String): String {
        return transport.post("$baseUrl/tx", rawTxHex, "text/plain").trim()
    }
}

private fun JsonObject.obj(key: String): JsonObject =
    if (has(key) && get(key).isJsonObject) getAsJsonObject(key) else JsonObject()
