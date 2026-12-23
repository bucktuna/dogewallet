package app.dogewallet.core

import app.dogewallet.core.network.ApiBackend
import app.dogewallet.core.network.BlockCypherClient
import app.dogewallet.core.network.EsploraClient
import app.dogewallet.core.network.HttpErrorBody
import app.dogewallet.core.network.HttpTransport
import app.dogewallet.core.network.NetworkClientFactory
import app.dogewallet.core.network.SoChainClient
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class SoChainClientTest {
    private val address = "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"
    private val txid = "aa".repeat(32)
    private val otherTxid = "bb".repeat(32)
    private val rawHex =
        "01000000011111111111111111111111111111111111111111111111111111111111111111000000006b483045022100a0904019a8441bb05a94f695bc1a07b277d2ca1d40a5ee9094b8639c084693ae0220653c6466e39265699fed484c17ed1fdbd10455e121381ac7e92b07db30e8e557012102cc6b0dc33aabcf3a23643e5e2919a80c50fb3dd2129ce409bbc5f0d4643d05e0ffffffff0200ca9a3b000000001976a9143bf96544e911ca728f5fabf5a4f3b65deab684c488ac30b567ee000000001976a9144a483568665dcdfa68dd58a1f62893448a64333988ac00000000"
    private val signedTxid = "cacd8bcc8018d7e80ef9e215dfdded93d98b0652d3c8e5775230475fc3166e32"
    private val prevHex = "0100000001" + "11".repeat(40)

    @Test
    fun parseSignedDogeConvertsDecimalStringsToExactKoinu() {
        assertEquals(6_223_540_467_666L, Amount.parseSignedDoge("62235.40467666"))
        assertEquals(0L, Amount.parseSignedDoge("0.00000000"))
        assertEquals(2_000_000L, Amount.parseSignedDoge("0.02000000"))
        assertEquals(-150_000_000L, Amount.parseSignedDoge("-1.50000000"))
        assertEquals(-1L, Amount.parseSignedDoge("-0.00000001"))
    }

    @Test
    fun balanceParsesNegativeUnconfirmedWithoutFloatingPoint() {
        val client = SoChainClient(
            ApiBackend.SOCHAIN_BASE_URL,
            DogecoinNetwork.MAINNET,
            RoutingTransport(
                gets = mapOf(
                    "/balance/DOGE/$address" to """
                        {"status":"success","data":{"confirmed":"62235.40467666","unconfirmed":"-1.50000000"}}
                    """.trimIndent(),
                ),
            ),
        )
        val balance = client.getBalance(address)
        assertEquals(6_223_540_467_666L, balance.confirmedKoinu)
        assertEquals(-150_000_000L, balance.unconfirmedKoinu)
        assertEquals(6_223_390_467_666L, balance.totalKoinu)
    }

    @Test
    fun addressSummaryUsesBalanceAndTransactions() {
        val transport = RoutingTransport(
            gets = mapOf(
                "/balance/DOGE/$address" to """
                    {"status":"success","data":{"confirmed":"1.00000000","unconfirmed":"0.02000000"}}
                """.trimIndent(),
                "/transactions/DOGE/$address/1" to """
                    {"status":"success","data":{"transactions":[
                      {"hash":"$txid","value_sent":"0.00000000","value_received":"0.02000000","balance_change":"0.02000000","time":1797355562,"block":6499793},
                      {"hash":"$otherTxid","value_sent":"1.50000000","value_received":"0.00000000","balance_change":"-1.50000000","time":1797355500,"block":null}
                    ]}}
                """.trimIndent(),
            ),
        )
        val client = SoChainClient(ApiBackend.SOCHAIN_BASE_URL, DogecoinNetwork.MAINNET, transport)
        val summary = client.getAddressSummary(address)
        assertEquals(100_000_000L, summary.balance.confirmedKoinu)
        assertEquals(2_000_000L, summary.balance.unconfirmedKoinu)
        assertEquals(2, summary.history.size)
        assertEquals(txid, summary.history[0].txid)
        assertEquals(2_000_000L, summary.history[0].amountKoinu)
        assertEquals(1, summary.history[0].confirmations)
        assertEquals(1_797_355_562L, summary.history[0].timestampEpochSeconds)
        assertTrue(summary.history[0].incoming)
        assertEquals(-150_000_000L, summary.history[1].amountKoinu)
        assertEquals(0, summary.history[1].confirmations)
        assertFalse(summary.history[1].incoming)
        assertEquals(2, transport.requestedGets.size)
    }

    @Test
    fun unspentOutputsCacheInlineTxHexAndSkipUnconfirmed() {
        val transport = RoutingTransport(
            gets = mapOf(
                "/unspent_outputs/DOGE/$address/1" to """
                    {"status":"success","data":{"outputs":[
                      {"hash":"$txid","index":0,"script":"76a91400","address":"$address","value":"1.00000000","block":2605714,"tx_hex":"$prevHex"},
                      {"hash":"$otherTxid","index":1,"script":"76a91400","address":"$address","value":"0.50000000","block":null,"tx_hex":"00"}
                    ]}}
                """.trimIndent(),
                "/unspent_outputs/DOGE/$address/2" to """
                    {"status":"success","data":{"outputs":[]}}
                """.trimIndent(),
            ),
        )
        val client = SoChainClient(ApiBackend.SOCHAIN_BASE_URL, DogecoinNetwork.MAINNET, transport)
        val utxos = client.getUtxos(address)
        assertEquals(1, utxos.size)
        assertEquals(txid, utxos.single().txid)
        assertEquals(100_000_000L, utxos.single().valueKoinu)
        assertEquals(prevHex, client.getRawTransactionHex(txid))
        assertTrue(transport.requestedGets.none { it.contains("/transaction/") })
        assertTrue(transport.requestedGets.none { it.contains("includeHex=true") })
    }

    @Test
    fun rawTransactionHexFallsBackToSoChainThenBlockCypher() {
        val transport = RoutingTransport(
            gets = mapOf(
                "/transaction/DOGE/$txid" to """{"status":"success","data":{"tx_hex":"$prevHex"}}""",
                "/txs/$otherTxid?includeHex=true" to """{"hex":"aabbcc"}""",
            ),
        )
        val client = SoChainClient(ApiBackend.SOCHAIN_BASE_URL, DogecoinNetwork.MAINNET, transport)
        assertEquals(prevHex, client.getRawTransactionHex(txid))
        assertEquals("aabbcc", client.getRawTransactionHex(otherTxid))
        assertTrue(transport.requestedGets.any { it.contains("/transaction/DOGE/$txid") })
        assertTrue(transport.requestedGets.any { it.contains("/txs/$otherTxid?includeHex=true") })
    }

    @Test
    fun broadcastUsesBlockCypherAndFallsBackToBlockchairOnMainnet429() {
        val success = RoutingTransport(
            posts = mutableListOf(
                PostResult("""{"tx":{"hash":"$signedTxid"}}"""),
            ),
        )
        val client = SoChainClient(ApiBackend.SOCHAIN_BASE_URL, DogecoinNetwork.MAINNET, success)
        assertEquals(signedTxid, client.broadcast(rawHex))
        assertTrue(success.requestedPosts.single().contains("api.blockcypher.com/v1/doge/main/txs/push"))

        val fallback = RoutingTransport(
            posts = mutableListOf(
                PostResult(error = HttpErrorBody.message(429, """{"error":"Limits exceeded"}""")),
                PostResult("""{"data":{"transaction_hash":"$signedTxid"}}"""),
            ),
        )
        val fallbackClient = SoChainClient(ApiBackend.SOCHAIN_BASE_URL, DogecoinNetwork.MAINNET, fallback)
        assertEquals(signedTxid, fallbackClient.broadcast(rawHex))
        assertEquals(2, fallback.requestedPosts.size)
        assertTrue(fallback.requestedPosts[1].contains("api.blockchair.com/dogecoin/push/transaction"))
    }

    @Test
    fun broadcastTreatsDuplicateAsSuccessAndSkipsBlockchairOnTestnet() {
        val duplicate = RoutingTransport(
            posts = mutableListOf(
                PostResult(
                    error = HttpErrorBody.message(
                        400,
                        """{"error":"Error validating transaction: Transaction with hash $signedTxid already exists."}""",
                    ),
                ),
            ),
        )
        val client = SoChainClient(ApiBackend.SOCHAIN_BASE_URL, DogecoinNetwork.MAINNET, duplicate)
        assertEquals(signedTxid, client.broadcast(rawHex))

        val testnet = RoutingTransport(
            posts = mutableListOf(
                PostResult(error = HttpErrorBody.message(429, """{"error":"Limits exceeded"}""")),
            ),
        )
        val testnetClient = SoChainClient(ApiBackend.SOCHAIN_BASE_URL, DogecoinNetwork.TESTNET, testnet)
        val error = org.junit.jupiter.api.Assertions.assertThrows(IllegalStateException::class.java) {
            testnetClient.broadcast(rawHex)
        }
        assertTrue(error.message!!.startsWith("HTTP 429"))
        assertEquals(1, testnet.requestedPosts.size)
        assertTrue(testnet.requestedPosts.single().contains("/doge/test3/txs/push"))
    }

    @Test
    fun factoryRoutesSoChainBlockCypherAndEsplora() {
        assertTrue(
            NetworkClientFactory.create(ApiBackend.SOCHAIN_BASE_URL, DogecoinNetwork.TESTNET) is SoChainClient,
        )
        assertTrue(
            NetworkClientFactory.create("https://api.blockcypher.com/v1/doge/main?token=abc") is BlockCypherClient,
        )
        assertTrue(
            NetworkClientFactory.create("https://doge-electrs-testnet-demo.qed.me") is EsploraClient,
        )
    }

    @Test
    fun legacyBlockCypherDefaultUrlsMigrateToSoChain() {
        assertEquals(
            ApiBackend.SOCHAIN_BASE_URL,
            ApiBackend.resolveStoredUrl(null, DogecoinNetwork.MAINNET),
        )
        assertEquals(
            ApiBackend.SOCHAIN_BASE_URL,
            ApiBackend.resolveStoredUrl("  ", DogecoinNetwork.TESTNET),
        )
        assertEquals(
            ApiBackend.SOCHAIN_BASE_URL,
            ApiBackend.resolveStoredUrl(ApiBackend.LEGACY_BLOCKCYPHER_MAINNET, DogecoinNetwork.MAINNET),
        )
        assertEquals(
            ApiBackend.SOCHAIN_BASE_URL,
            ApiBackend.resolveStoredUrl("${ApiBackend.LEGACY_BLOCKCYPHER_TESTNET}/", DogecoinNetwork.TESTNET),
        )
        assertEquals(
            "https://api.blockcypher.com/v1/doge/main?token=abc",
            ApiBackend.resolveStoredUrl("https://api.blockcypher.com/v1/doge/main?token=abc", DogecoinNetwork.MAINNET),
        )
        assertEquals(
            "https://example.com/esplora",
            ApiBackend.resolveStoredUrl("https://example.com/esplora", DogecoinNetwork.MAINNET),
        )
        assertEquals("https://sochain.com/api/v3", DogecoinNetwork.MAINNET.defaultApiBaseUrl)
        assertEquals("https://sochain.com/api/v3", DogecoinNetwork.TESTNET.defaultApiBaseUrl)
    }

    private data class PostResult(val body: String = "", val error: String? = null)

    private class RoutingTransport(
        private val gets: Map<String, String> = emptyMap(),
        private val posts: MutableList<PostResult> = mutableListOf(),
    ) : HttpTransport {
        val requestedGets = mutableListOf<String>()
        val requestedPosts = mutableListOf<String>()

        override fun get(url: String): String {
            requestedGets.add(url)
            val match = gets.keys.sortedByDescending { it.length }.firstOrNull { url.contains(it) }
                ?: error("Unexpected GET $url")
            return gets.getValue(match)
        }

        override fun post(url: String, body: String, contentType: String): String {
            requestedPosts.add(url)
            val next = posts.removeFirstOrNull() ?: error("Unexpected POST $url")
            next.error?.let { throw IllegalStateException(it) }
            return next.body
        }
    }
}
