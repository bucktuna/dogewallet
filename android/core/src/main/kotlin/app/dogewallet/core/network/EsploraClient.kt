package app.dogewallet.core.network

import app.dogewallet.core.ExplorerHistory
import app.dogewallet.core.ExplorerUtxo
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
        val confirmed = app.dogewallet.core.Amount.subtract(chain.long("funded_txo_sum"), chain.long("spent_txo_sum"))
        val unconfirmed = app.dogewallet.core.Amount.subtract(mempool.long("funded_txo_sum"), mempool.long("spent_txo_sum"))
        return WalletBalance(confirmed, unconfirmed)
    }

    override fun getUtxos(address: String): List<Utxo> {
        val array = JsonParser.parseString(transport.get("$baseUrl/address/$address/utxo")).asJsonArray
        val utxos = mutableListOf<Utxo>()
        for (element in array) {
            val item = element.asJsonObject
            val utxo = Utxo(
                txid = item.string("txid"),
                vout = item.int("vout"),
                valueKoinu = item.long("value"),
            )
            app.dogewallet.core.CoinSelection.validateUtxo(utxo)
            if (!ExplorerUtxo.isConfirmedEsplora(item)) continue
            utxos.add(utxo)
        }
        return ExplorerUtxo.dedupe(utxos)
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
                        val value = prev.long("value")
                        app.dogewallet.core.Amount.requireMoneyRange(value)
                        delta = app.dogewallet.core.Amount.subtract(delta, value)
                    }
                }
                for (voutEl in tx.array("vout")) {
                    val out = voutEl.asJsonObject
                    if (out.optString("scriptpubkey_address") == address) {
                        val value = out.long("value")
                        app.dogewallet.core.Amount.requireMoneyRange(value)
                        delta = app.dogewallet.core.Amount.add(delta, value)
                    }
                }
                val status = tx.obj("status")
                val confirmedFlag = status.bool("confirmed")
                val blockTime = status.get("block_time")
                items.add(
                    HistoryItem(
                        txid = txid,
                        amountKoinu = delta,
                        confirmations = if (confirmedFlag) 1 else 0,
                        timestampEpochSeconds = if (status.has("block_time") && blockTime != null && !blockTime.isJsonNull) {
                            status.long("block_time")
                        } else {
                            null
                        },
                        incoming = delta >= 0,
                    )
                )
            }
        }
        consume(mempool)
        val unconfirmedItems = items.toList()
        items.clear()
        consume(confirmed)
        return ExplorerHistory.merge(unconfirmedItems, items)
    }

    override fun getRawTransactionHex(txid: String): String {
        require(app.dogewallet.core.Outpoint.isValidTxid(txid)) { "txid must be 32-byte hex" }
        val hex = transport.get("$baseUrl/tx/$txid/hex").trim()
        require(hex.isNotEmpty()) { "previous transaction hex is missing" }
        return hex
    }

    override fun broadcast(rawTxHex: String): String {
        val localTxid = app.dogewallet.core.BroadcastTxid.fromRawHex(rawTxHex)
        return try {
            transport.post("$baseUrl/tx", rawTxHex, "text/plain").trim()
        } catch (error: Exception) {
            if (app.dogewallet.core.BroadcastTxid.isAlreadyAccepted(error.message.orEmpty(), localTxid)) {
                localTxid
            } else {
                throw error
            }
        }
    }
}

private fun JsonObject.obj(key: String): JsonObject =
    if (has(key) && get(key).isJsonObject) getAsJsonObject(key) else JsonObject()
