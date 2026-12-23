package app.dogewallet.core.network

import java.io.ByteArrayOutputStream
import java.io.InputStream

object HttpResponseLimit {
    const val MAX_HTTP_RESPONSE_BYTES = 2 * 1024 * 1024

    fun requireContentLength(contentLength: Long, maxBytes: Int = MAX_HTTP_RESPONSE_BYTES) {
        if (contentLength > maxBytes) {
            throw IllegalStateException("HTTP response exceeds the 2 MiB limit.")
        }
    }

    fun requireBodySize(size: Int, maxBytes: Int = MAX_HTTP_RESPONSE_BYTES) {
        if (size > maxBytes) {
            throw IllegalStateException("HTTP response exceeds the 2 MiB limit.")
        }
    }

    fun readBounded(
        stream: InputStream,
        contentLength: Long = -1,
        maxBytes: Int = MAX_HTTP_RESPONSE_BYTES,
    ): ByteArray {
        requireContentLength(contentLength, maxBytes)
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(8_192)
        var total = 0
        while (true) {
            val read = stream.read(buffer)
            if (read < 0) break
            total += read
            requireBodySize(total, maxBytes)
            output.write(buffer, 0, read)
        }
        return output.toByteArray()
    }
}
