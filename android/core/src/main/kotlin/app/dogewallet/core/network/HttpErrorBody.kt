package app.dogewallet.core.network

import com.google.gson.JsonElement
import com.google.gson.JsonParser

object HttpErrorBody {
    const val MAX_REASON_CHARS = 160

    fun message(code: Int, body: String): String {
        val reason = extractReason(body)
        return if (reason.isNullOrEmpty()) {
            "HTTP $code from wallet API"
        } else {
            "HTTP $code from wallet API: $reason"
        }
    }

    fun extractReason(body: String): String? {
        val trimmed = body.trim()
        if (trimmed.isEmpty()) return null
        val parsed = parseJsonReason(trimmed)
        return sanitize(parsed ?: trimmed)
    }

    fun sanitize(text: String): String? {
        val cleaned = buildString(text.length) {
            for (ch in text) {
                if (ch.code < 0x20 || ch.code == 0x7F) {
                    if (isNotEmpty() && last() != ' ') append(' ')
                } else {
                    append(ch)
                }
            }
        }.trim().replace(Regex(" +"), " ")
        if (cleaned.isEmpty()) return null
        return if (cleaned.length <= MAX_REASON_CHARS) cleaned else cleaned.take(MAX_REASON_CHARS)
    }

    private fun parseJsonReason(text: String): String? {
        val element = try {
            JsonParser.parseString(text)
        } catch (_: Exception) {
            return null
        }
        if (!element.isJsonObject) return null
        val obj = element.asJsonObject
        stringValue(obj.get("error"))?.let { return it }
        val errors = obj.get("errors") ?: return null
        if (!errors.isJsonArray) return stringValue(errors)
        val parts = errors.asJsonArray.mapNotNull { item ->
            stringValue(item) ?: if (item.isJsonObject) stringValue(item.asJsonObject.get("error")) else null
        }
        return parts.takeIf { it.isNotEmpty() }?.joinToString("; ")
    }

    private fun stringValue(element: JsonElement?): String? {
        if (element == null || element.isJsonNull || !element.isJsonPrimitive) return null
        val primitive = element.asJsonPrimitive
        if (!primitive.isString) return null
        return primitive.asString.takeIf { it.isNotBlank() }
    }
}
