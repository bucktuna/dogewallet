package app.dogewallet.core

import app.dogewallet.core.network.HttpRateLimit

object RefreshError {
    fun message(error: Throwable): String {
        val detail = error.message?.trim()?.takeIf { it.isNotEmpty() }
        return when {
            HttpRateLimit.isRateLimited(detail) ->
                "Could not refresh: Dogecoin API rate limit reached. $detail"
            detail != null ->
                "Could not refresh from the Dogecoin API: $detail"
            else ->
                "Could not refresh from the Dogecoin API."
        }
    }
}
