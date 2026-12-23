package app.dogewallet.core.network

object HttpRateLimit {
    const val GET_RETRY_DELAY_MS = 1_200L
    const val POST_SEND_REFRESH_DELAY_MS = 1_500L

    fun isRateLimited(message: String?): Boolean =
        message?.startsWith("HTTP 429") == true
}
