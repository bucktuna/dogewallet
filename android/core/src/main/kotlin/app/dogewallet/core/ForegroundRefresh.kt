package app.dogewallet.core

/**
 * Foreground Home refresh cadence. SoChain allows frequent polling, so Home
 * refreshes every 15s and backs off up to 120s after HTTP 429.
 */
object ForegroundRefresh {
    const val INTERVAL_MS = 15_000L
    const val MAX_INTERVAL_MS = 120_000L
    const val RESUME_THROTTLE_MS = 5_000L

    fun shouldRefreshOnResume(
        lastRefreshAtMs: Long?,
        nowMs: Long,
        isRateLimited: Boolean = false,
    ): Boolean {
        if (lastRefreshAtMs == null) return true
        val elapsedMs = nowMs - lastRefreshAtMs
        if (elapsedMs < RESUME_THROTTLE_MS) return false
        // After the 5s throttle, resume always refreshes. A previous 429 is an
        // extra reason not to skip, so Home does not stay stale after reopen.
        return isRateLimited || elapsedMs >= RESUME_THROTTLE_MS
    }

    fun nextIntervalMs(currentIntervalMs: Long, rateLimited: Boolean): Long {
        if (!rateLimited) return INTERVAL_MS
        val base = if (currentIntervalMs < INTERVAL_MS) INTERVAL_MS else currentIntervalMs
        val doubled = if (base > MAX_INTERVAL_MS / 2) MAX_INTERVAL_MS else base * 2
        return doubled.coerceAtMost(MAX_INTERVAL_MS)
    }
}
