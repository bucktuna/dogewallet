package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import java.io.ByteArrayOutputStream

class PushDataTest {
    @Test
    fun writePushDataCanonicalOpcodes() {
        assertPush(count = 0, prefix = byteArrayOf(0x00))
        assertPush(count = 33, prefix = byteArrayOf(33))
        assertPush(count = 72, prefix = byteArrayOf(72))
        assertPush(count = 76, prefix = byteArrayOf(0x4c, 76))
        assertPush(count = 256, prefix = byteArrayOf(0x4d, 0x00, 0x01))
    }

    private fun assertPush(count: Int, prefix: ByteArray) {
        val payload = ByteArray(count) { 0xab.toByte() }
        val out = ByteArrayOutputStream()
        DogecoinTransaction.writePushData(out, payload)
        val encoded = out.toByteArray()
        assertArrayEquals(prefix, encoded.copyOfRange(0, prefix.size))
        assertEquals(prefix.size + count, encoded.size)
        if (count > 0) {
            assertArrayEquals(payload, encoded.copyOfRange(prefix.size, encoded.size))
        }
    }
}
