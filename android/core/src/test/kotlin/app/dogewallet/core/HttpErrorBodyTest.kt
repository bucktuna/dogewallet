package app.dogewallet.core

import app.dogewallet.core.network.HttpErrorBody
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

class HttpErrorBodyTest {
    @Test
    fun extractsBlockCypherJsonError() {
        val body = """{"error":"Error validating transaction: Transaction fee is too low"}"""
        assertEquals(
            "HTTP 400 from wallet API: Error validating transaction: Transaction fee is too low",
            HttpErrorBody.message(400, body),
        )
    }

    @Test
    fun extractsErrorsArrayAndPlainText() {
        assertEquals(
            "first problem; second problem",
            HttpErrorBody.extractReason("""{"errors":["first problem",{"error":"second problem"}]}"""),
        )
        assertEquals(
            "HTTP 502 from wallet API: upstream unavailable",
            HttpErrorBody.message(502, "upstream unavailable"),
        )
    }

    @Test
    fun sanitizesControlCharactersAndCapsLength() {
        val dirty = "bad\nfee\u0000too\tlow" + "x".repeat(200)
        val sanitized = HttpErrorBody.sanitize(dirty)!!
        assertEquals(false, sanitized.contains('\n'))
        assertEquals(false, sanitized.contains('\u0000'))
        assertEquals(HttpErrorBody.MAX_REASON_CHARS, sanitized.length)
        assertEquals("bad fee too low" + "x".repeat(200).take(HttpErrorBody.MAX_REASON_CHARS - 15), sanitized)
        assertNull(HttpErrorBody.extractReason("\n\t"))
        assertEquals("HTTP 400 from wallet API", HttpErrorBody.message(400, "   "))
    }
}
