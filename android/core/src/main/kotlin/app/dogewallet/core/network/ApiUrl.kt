package app.dogewallet.core.network

import java.net.URI

object ApiUrl {
    fun requireHttps(raw: String): String {
        require(raw.length <= 2048) { "API URL must use https:// and include a host." }
        val trimmed = raw.trim().trimEnd('/')
        require(trimmed.none { it.code < 0x20 || it.code == 0x7F }) {
            "API URL must use https:// and include a host."
        }
        require(trimmed.isNotEmpty()) { "API URL must use https:// and include a host." }
        val uri = try {
            URI(trimmed)
        } catch (_: Exception) {
            throw IllegalArgumentException("API URL must use https:// and include a host.")
        }
        val scheme = uri.scheme?.lowercase()
        val host = uri.host
        require(scheme == "https" && !host.isNullOrBlank()) {
            "API URL must use https:// and include a host."
        }
        return trimmed
    }
}
