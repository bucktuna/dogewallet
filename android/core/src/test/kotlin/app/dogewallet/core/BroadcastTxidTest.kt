package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class BroadcastTxidTest {
    private val local = "cacd8bcc8018d7e80ef9e215dfdded93d98b0652d3c8e5775230475fc3166e32"

    @Test
    fun matchingServerTxidReturnsLocalLowercase() {
        assertEquals(local, BroadcastTxid.verifiedLocalTxid(local, local))
        assertEquals(local, BroadcastTxid.verifiedLocalTxid("  ${local.uppercase()}\n", local.uppercase()))
    }

    @Test
    fun mismatchedServerTxidRejected() {
        val other = "ab".repeat(32)
        val error = assertThrows(IllegalArgumentException::class.java) {
            BroadcastTxid.verifiedLocalTxid(other, local)
        }
        assertTrue(error.message!!.contains("broadcast txid mismatch"))
        assertTrue(error.message!!.contains(other))
        assertTrue(error.message!!.contains(local))
    }

    @Test
    fun malformedServerTxidRejected() {
        val malformed = assertThrows(IllegalArgumentException::class.java) {
            BroadcastTxid.verifiedLocalTxid("not-a-txid", local)
        }
        assertTrue(malformed.message!!.contains("malformed"))
        val blank = assertThrows(IllegalArgumentException::class.java) {
            BroadcastTxid.verifiedLocalTxid("   ", local)
        }
        assertTrue(blank.message!!.contains("malformed"))
    }
}
