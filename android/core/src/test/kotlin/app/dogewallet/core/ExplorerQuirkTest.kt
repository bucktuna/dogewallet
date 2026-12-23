package app.dogewallet.core

import app.dogewallet.core.network.BlockCypherClient
import app.dogewallet.core.network.EsploraClient
import app.dogewallet.core.network.HttpTransport
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class ExplorerQuirkTest {
    private val address = "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"
    private val confirmedTxid = "aa".repeat(32)
    private val mempoolTxid = "bb".repeat(32)
    private val sharedTxid = "cc".repeat(32)

    @Test
    fun esploraHistoryDedupesMempoolAndConfirmedByTxid() {
        val mempool = """
            [${esploraTx(mempoolTxid, false, 100_000_000)},
             ${esploraTx(sharedTxid.uppercase(), false, 200_000_000)}]
        """.trimIndent()
        val confirmed = """
            [${esploraTx(sharedTxid, true, 200_000_000)},
             ${esploraTx(confirmedTxid, true, 300_000_000)},
             ${esploraTx(confirmedTxid.uppercase(), true, 300_000_000)}]
        """.trimIndent()
        val client = EsploraClient(
            "https://example.com",
            RoutingTransport(
                mapOf(
                    "/txs/mempool" to mempool,
                    "/txs" to confirmed,
                )
            ),
        )
        val history = client.getHistory(address)
        assertEquals(listOf(mempoolTxid, sharedTxid, confirmedTxid), history.map { it.txid.lowercase() })
        assertEquals(0, history[0].confirmations)
        assertEquals(1, history[1].confirmations)
        assertEquals(1, history[2].confirmations)
    }

    @Test
    fun esploraUtxoParsingFiltersUnconfirmed() {
        val json = """
            [
              {"txid":"$confirmedTxid","vout":0,"value":100000000,"status":{"confirmed":true}},
              {"txid":"$mempoolTxid","vout":1,"value":200000000,"status":{"confirmed":false}},
              {"txid":"$sharedTxid","vout":0,"value":300000000}
            ]
        """.trimIndent()
        val client = EsploraClient("https://example.com", RoutingTransport(mapOf("/utxo" to json)))
        val utxos = client.getUtxos(address)
        assertEquals(1, utxos.size)
        assertEquals(confirmedTxid, utxos[0].txid)
        assertEquals(100_000_000L, utxos[0].valueKoinu)
    }

    @Test
    fun blockCypherParsesUnconfirmedTxrefsAndPaginates() {
        val page1 = """
            {
              "hasMore": true,
              "unconfirmed_txrefs": [
                {"tx_hash":"$mempoolTxid","value":100000000,"confirmations":0}
              ],
              "txrefs": [
                {"tx_hash":"$confirmedTxid","value":200000000,"confirmations":3,"block_height":120,"tx_output_n":0,"spent":false},
                {"tx_hash":"$sharedTxid","value":300000000,"confirmations":2,"block_height":110,"tx_output_n":1,"spent":false}
              ]
            }
        """.trimIndent()
        val page2 = """
            {
              "hasMore": true,
              "txrefs": [
                {"tx_hash":"${confirmedTxid.uppercase()}","value":200000000,"confirmations":4,"block_height":90,"tx_output_n":0,"spent":false},
                {"tx_hash":"${"dd".repeat(32)}","value":400000000,"confirmations":5,"block_height":80,"tx_output_n":0,"spent":false}
              ]
            }
        """.trimIndent()
        val stalled = """
            {
              "hasMore": true,
              "txrefs": [
                {"tx_hash":"${"dd".repeat(32)}","value":400000000,"confirmations":5,"block_height":80,"tx_output_n":0,"spent":false}
              ]
            }
        """.trimIndent()
        val transport = RoutingTransport(
            mapOf(
                "before=111" to page2,
                "before=81" to stalled,
                "/addrs/" to page1,
            )
        )
        val client = BlockCypherClient("https://api.blockcypher.com/v1/doge/main", transport)
        val history = client.getHistory(address)
        assertEquals(
            listOf(mempoolTxid, confirmedTxid, sharedTxid, "dd".repeat(32)),
            history.map { it.txid.lowercase() },
        )
        assertEquals(0, history[0].confirmations)
        assertTrue(transport.requested.any { it.contains("before=111") })
        assertTrue(transport.requested.any { it.contains("before=81") })

        transport.requested.clear()
        val utxos = client.getUtxos(address)
        assertEquals(setOf(confirmedTxid, sharedTxid, "dd".repeat(32)), utxos.map { it.txid.lowercase() }.toSet())
        assertEquals(3, utxos.size)
        assertFalse(utxos.any { it.txid.equals(mempoolTxid, ignoreCase = true) })
    }

    @Test
    fun esploraHistoryAcceptsNullBlockTime() {
        val json = """
            [{"txid":"$confirmedTxid","vin":[],"vout":[{"scriptpubkey_address":"$address","value":100000000}],"status":{"confirmed":false,"block_time":null}}]
        """.trimIndent()
        val client = EsploraClient(
            "https://example.com",
            RoutingTransport(
                mapOf(
                    "/txs/mempool" to "[]",
                    "/txs" to json,
                )
            ),
        )
        val history = client.getHistory(address)
        assertEquals(1, history.size)
        assertEquals(confirmedTxid, history[0].txid)
        assertNull(history[0].timestampEpochSeconds)
    }

    @Test
    fun blockCypherUtxosRequirePositiveConfirmations() {
        val json = """
            {
              "hasMore": false,
              "txrefs": [
                {"tx_hash":"$confirmedTxid","value":100000000,"confirmations":3,"block_height":120,"tx_output_n":0,"spent":false},
                {"tx_hash":"$mempoolTxid","value":200000000,"block_height":120,"tx_output_n":1,"spent":false},
                {"tx_hash":"$sharedTxid","value":300000000,"confirmations":null,"block_height":120,"tx_output_n":2,"spent":false},
                {"tx_hash":"${"dd".repeat(32)}","value":400000000,"confirmations":0,"block_height":120,"tx_output_n":3,"spent":false}
              ]
            }
        """.trimIndent()
        val client = BlockCypherClient(
            "https://api.blockcypher.com/v1/doge/main",
            RoutingTransport(mapOf("/addrs/" to json)),
        )
        val utxos = client.getUtxos(address)
        assertEquals(listOf(confirmedTxid), utxos.map { it.txid })
    }

    @Test
    fun blockCypherHistoryAggregatesSameTxidDeltas() {
        val json = """
            {
              "hasMore": false,
              "txrefs": [
                {"tx_hash":"$confirmedTxid","value":500000000,"confirmations":3,"block_height":120,"tx_input_n":0},
                {"tx_hash":"${confirmedTxid.uppercase()}","value":200000000,"confirmations":3,"block_height":120,"tx_output_n":1}
              ]
            }
        """.trimIndent()
        val client = BlockCypherClient(
            "https://api.blockcypher.com/v1/doge/main",
            RoutingTransport(mapOf("/addrs/" to json)),
        )
        val history = client.getHistory(address)
        assertEquals(1, history.size)
        assertEquals(-300_000_000L, history[0].amountKoinu)
        assertFalse(history[0].incoming)
    }

    @Test
    fun blockCypherAddressSummaryUsesASingleAddrsRequest() {
        val json = """
            {
              "balance": 850000000,
              "unconfirmed_balance": 20000000,
              "final_balance": 870000000,
              "hasMore": false,
              "unconfirmed_txrefs": [
                {"tx_hash":"$mempoolTxid","value":20000000,"tx_output_n":0}
              ],
              "txrefs": [
                {"tx_hash":"$confirmedTxid","value":850000000,"confirmations":3,"block_height":120,"tx_output_n":0}
              ]
            }
        """.trimIndent()
        val transport = RoutingTransport(mapOf("/addrs/" to json))
        val client = BlockCypherClient("https://api.blockcypher.com/v1/doge/main", transport)
        val summary = client.getAddressSummary(address)
        assertEquals(1, transport.requested.size)
        assertTrue(transport.requested.single().contains("/addrs/$address?limit=50"))
        assertFalse(transport.requested.single().contains("/balance"))
        assertEquals(850_000_000L, summary.balance.confirmedKoinu)
        assertEquals(20_000_000L, summary.balance.unconfirmedKoinu)
        assertEquals(870_000_000L, summary.balance.totalKoinu)
        assertEquals(listOf(mempoolTxid, confirmedTxid), summary.history.map { it.txid.lowercase() })
    }

    @Test
    fun esploraAddressSummaryStillLoadsBalanceAndHistory() {
        val balanceJson = """
            {
              "chain_stats": {"funded_txo_sum": 300000000, "spent_txo_sum": 0},
              "mempool_stats": {"funded_txo_sum": 0, "spent_txo_sum": 0}
            }
        """.trimIndent()
        val historyJson = """
            [${esploraTx(confirmedTxid, true, 300_000_000)}]
        """.trimIndent()
        val transport = RoutingTransport(
            mapOf(
                "/address/$address/txs/mempool" to "[]",
                "/address/$address/txs" to historyJson,
                "/address/$address" to balanceJson,
            )
        )
        val client = EsploraClient("https://example.com", transport)
        val summary = client.getAddressSummary(address)
        assertEquals(300_000_000L, summary.balance.totalKoinu)
        assertEquals(listOf(confirmedTxid), summary.history.map { it.txid.lowercase() })
        assertTrue(transport.requested.size >= 2)
    }

    @Test
    fun blockCypherPaginationCursorStopsWhenHeightDoesNotDecrease() {
        assertEquals(111, BlockCypherPaging.nextBefore(true, 1, 110, null))
        assertNull(BlockCypherPaging.nextBefore(true, 2, 110, 110))
        assertEquals(81, BlockCypherPaging.nextBefore(true, 2, 80, 110))
        assertNull(BlockCypherPaging.nextBefore(true, 5, 50, 80))
        assertNull(BlockCypherPaging.nextBefore(false, 1, 110, null))
        val refs = com.google.gson.JsonParser.parseString(
            """[{"block_height":120},{"block_height":110}]"""
        ).asJsonArray
        assertEquals(110, BlockCypherPaging.lowestBlockHeight(refs))
    }

    private fun esploraTx(txid: String, confirmed: Boolean, value: Long): String =
        """{"txid":"$txid","vin":[],"vout":[{"scriptpubkey_address":"$address","value":$value}],"status":{"confirmed":$confirmed}}"""

    private class RoutingTransport(private val routes: Map<String, String>) : HttpTransport {
        val requested = mutableListOf<String>()

        override fun get(url: String): String {
            requested.add(url)
            val match = routes.keys.sortedByDescending { it.length }.firstOrNull { url.contains(it) }
                ?: error("Unexpected URL $url")
            return routes.getValue(match)
        }

        override fun post(url: String, body: String, contentType: String): String = get(url)
    }
}
