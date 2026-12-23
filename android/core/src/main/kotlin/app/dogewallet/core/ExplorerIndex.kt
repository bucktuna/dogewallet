package app.dogewallet.core

import app.dogewallet.core.network.HistoryItem
import app.dogewallet.core.network.int
import com.google.gson.JsonArray
import com.google.gson.JsonObject

object ExplorerHistory {
    fun merge(unconfirmed: List<HistoryItem>, confirmed: List<HistoryItem>): List<HistoryItem> {
        val confirmedByTxid = linkedMapOf<String, HistoryItem>()
        for (item in confirmed) {
            val key = item.txid.lowercase()
            if (key !in confirmedByTxid) {
                confirmedByTxid[key] = item
            }
        }
        val seenUnconfirmed = HashSet<String>()
        val merged = mutableListOf<HistoryItem>()
        for (item in unconfirmed) {
            val key = item.txid.lowercase()
            if (key in confirmedByTxid) continue
            if (seenUnconfirmed.add(key)) {
                merged.add(item)
            }
        }
        merged.addAll(confirmedByTxid.values)
        return merged
    }
}

object ExplorerUtxo {
    fun dedupe(utxos: List<Utxo>): List<Utxo> {
        val seen = HashSet<Pair<String, Int>>()
        return utxos.filter { seen.add(it.txid.lowercase() to it.vout) }
    }

    fun isConfirmedEsplora(item: JsonObject): Boolean {
        val status = if (item.has("status") && item.get("status").isJsonObject) {
            item.getAsJsonObject("status")
        } else {
            JsonObject()
        }
        return status.has("confirmed") && !status.get("confirmed").isJsonNull && status.get("confirmed").asBoolean
    }
}

object BlockCypherPaging {
    const val MAX_PAGES = 5

    fun lowestBlockHeight(txrefs: JsonArray): Int? {
        var lowest: Int? = null
        for (element in txrefs) {
            val ref = element.asJsonObject
            if (!ref.has("block_height") || ref.get("block_height").isJsonNull) continue
            val height = ref.int("block_height")
            if (lowest == null || height < lowest) {
                lowest = height
            }
        }
        return lowest
    }

    fun nextBefore(
        hasMore: Boolean,
        pagesFetched: Int,
        lowestBlockHeight: Int?,
        previousLowest: Int?,
    ): Int? {
        if (!hasMore || pagesFetched >= MAX_PAGES || lowestBlockHeight == null) return null
        if (lowestBlockHeight <= 0) return null
        val next = lowestBlockHeight + 1
        if (previousLowest != null) {
            val previousBefore = if (previousLowest > 0) previousLowest + 1 else previousLowest
            if (next == previousBefore || lowestBlockHeight >= previousLowest) return null
        }
        return next
    }
}
