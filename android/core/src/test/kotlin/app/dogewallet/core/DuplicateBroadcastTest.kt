package app.dogewallet.core

import app.dogewallet.core.network.BlockCypherClient
import app.dogewallet.core.network.EsploraClient
import app.dogewallet.core.network.HttpErrorBody
import app.dogewallet.core.network.HttpTransport
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class DuplicateBroadcastTest {
    private val rawHex =
        "01000000011111111111111111111111111111111111111111111111111111111111111111000000006b483045022100a0904019a8441bb05a94f695bc1a07b277d2ca1d40a5ee9094b8639c084693ae0220653c6466e39265699fed484c17ed1fdbd10455e121381ac7e92b07db30e8e557012102cc6b0dc33aabcf3a23643e5e2919a80c50fb3dd2129ce409bbc5f0d4643d05e0ffffffff0200ca9a3b000000001976a9143bf96544e911ca728f5fabf5a4f3b65deab684c488ac30b567ee000000001976a9144a483568665dcdfa68dd58a1f62893448a64333988ac00000000"
    private val txid = "cacd8bcc8018d7e80ef9e215dfdded93d98b0652d3c8e5775230475fc3166e32"

    @Test
    fun blockCypherAlreadyExistsReturnsComputedTxid() {
        val message = HttpErrorBody.message(
            400,
            """{"error":"Error validating transaction: Transaction with hash $txid already exists."}""",
        )
        val client = BlockCypherClient("https://api.blockcypher.com/v1/doge/main", FailingTransport(message))
        assertEquals(txid, client.broadcast(rawHex))
    }

    @Test
    fun blockCypherFeeTooLowStillThrowsSanitizedMessage() {
        val message = HttpErrorBody.message(
            400,
            """{"error":"Error validating transaction: Transaction fee too low"}""",
        )
        val client = BlockCypherClient("https://api.blockcypher.com/v1/doge/main", FailingTransport(message))
        val error = assertThrows(IllegalStateException::class.java) { client.broadcast(rawHex) }
        assertEquals("HTTP 400 from wallet API: Error validating transaction: Transaction fee too low", error.message)
    }

    @Test
    fun esploraAlreadyKnownReturnsComputedTxid() {
        val message = HttpErrorBody.message(400, "txn-already-known")
        val client = EsploraClient("https://example.com", FailingTransport(message))
        assertEquals(txid, client.broadcast(rawHex))
    }

    @Test
    fun conflictingHashIsNotTreatedAsSuccess() {
        val other = "ab".repeat(32)
        val message = HttpErrorBody.message(
            400,
            """{"error":"Error validating transaction: Transaction with hash $other already exists."}""",
        )
        val client = BlockCypherClient("https://api.blockcypher.com/v1/doge/main", FailingTransport(message))
        val error = assertThrows(IllegalStateException::class.java) { client.broadcast(rawHex) }
        assertTrue(error.message!!.contains(other))
        assertTrue(error.message!!.contains("already exists"))
    }

    private class FailingTransport(private val message: String) : HttpTransport {
        override fun get(url: String): String = error("GET should not be used during broadcast")
        override fun post(url: String, body: String, contentType: String): String {
            throw IllegalStateException(message)
        }
    }
}
