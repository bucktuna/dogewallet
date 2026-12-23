package app.dogewallet.core

import app.dogewallet.core.network.HttpRateLimit
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class RefreshAndRateLimitTest {
    @Test
    fun detectsHttp429Messages() {
        assertTrue(HttpRateLimit.isRateLimited("HTTP 429 from wallet API: rate limit exceeded"))
        assertFalse(HttpRateLimit.isRateLimited("HTTP 400 from wallet API: fee too low"))
        assertFalse(HttpRateLimit.isRateLimited(null))
    }

    @Test
    fun refreshErrorSurfacesRateLimitAndNetworkReasons() {
        assertEquals(
            "Could not refresh: Dogecoin API rate limit reached. HTTP 429 from wallet API: Limits reached.",
            RefreshError.message(IllegalStateException("HTTP 429 from wallet API: Limits reached.")),
        )
        assertEquals(
            "Could not refresh from the Dogecoin API: HTTP 503 from wallet API: upstream unavailable",
            RefreshError.message(IllegalStateException("HTTP 503 from wallet API: upstream unavailable")),
        )
        assertEquals(
            "Could not refresh from the Dogecoin API.",
            RefreshError.message(IllegalStateException("")),
        )
    }
}
