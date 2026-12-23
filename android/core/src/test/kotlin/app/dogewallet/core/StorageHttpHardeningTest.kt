package app.dogewallet.core

import app.dogewallet.core.network.ApiUrl
import app.dogewallet.core.network.HttpResponseLimit
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Test
import java.io.ByteArrayInputStream

class StorageHttpHardeningTest {
    @Test
    fun httpsUrlValidationAcceptsValidHostsAndRejectsUnsafeSchemes() {
        assertEquals("https://api.blockcypher.com/v1/doge/main", ApiUrl.requireHttps("https://api.blockcypher.com/v1/doge/main/"))
        assertEquals("https://example.com", ApiUrl.requireHttps("  https://example.com  "))
        assertThrows(IllegalArgumentException::class.java) { ApiUrl.requireHttps("http://example.com") }
        assertThrows(IllegalArgumentException::class.java) { ApiUrl.requireHttps("https://") }
        assertThrows(IllegalArgumentException::class.java) { ApiUrl.requireHttps("https:///path") }
        assertThrows(IllegalArgumentException::class.java) { ApiUrl.requireHttps("file:///tmp/wallet") }
        assertThrows(IllegalArgumentException::class.java) { ApiUrl.requireHttps("javascript:alert(1)") }
        assertThrows(IllegalArgumentException::class.java) { ApiUrl.requireHttps("not a url") }
    }

    @Test
    fun boundedHttpResponseAcceptsPayloadWithinLimitAndRejectsOverflow() {
        val within = ByteArray(32) { 7 }
        HttpResponseLimit.requireContentLength(within.size.toLong(), maxBytes = 32)
        HttpResponseLimit.requireBodySize(within.size, maxBytes = 32)
        assertArrayEquals(within, HttpResponseLimit.readBounded(ByteArrayInputStream(within), within.size.toLong(), 32))

        assertThrows(IllegalStateException::class.java) {
            HttpResponseLimit.requireContentLength(33, maxBytes = 32)
        }
        assertThrows(IllegalStateException::class.java) {
            HttpResponseLimit.requireBodySize(33, maxBytes = 32)
        }
        assertThrows(IllegalStateException::class.java) {
            HttpResponseLimit.readBounded(ByteArrayInputStream(ByteArray(33)), -1, 32)
        }
        assertThrows(IllegalStateException::class.java) {
            HttpResponseLimit.readBounded(ByteArrayInputStream(ByteArray(8)), 33, 32)
        }
    }
}
