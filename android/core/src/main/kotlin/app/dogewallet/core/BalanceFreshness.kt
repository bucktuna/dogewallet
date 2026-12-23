package app.dogewallet.core

/**
 * Tiny Home caption under the balance. Relative times use whole minutes and
 * never trigger a network call.
 */
object BalanceFreshness {
    fun label(
        isRefreshing: Boolean,
        isRateLimited: Boolean,
        lastSyncedAtMs: Long?,
        nowMs: Long,
    ): String? {
        if (isRefreshing) return "Refreshing..."
        if (isRateLimited) return "Waiting on API, retrying..."
        val syncedAt = lastSyncedAtMs ?: return null
        val ageMs = (nowMs - syncedAt).coerceAtLeast(0L)
        val minutes = ageMs / 60_000L
        return when {
            minutes < 1L -> "Updated just now"
            minutes == 1L -> "Updated 1m ago"
            minutes < 60L -> "Updated ${minutes}m ago"
            else -> "Updated >1h ago"
        }
    }
}

/**
 * Tracks the last successful balance sync, HTTP 429 state, and the foreground
 * refresh interval. Unlock, resume, and manual refresh reset the interval so a
 * previous rate-limit backoff cannot trap Home in a multi-minute sleep.
 */
class BalanceSyncStatus {
    var lastSyncedAtMs: Long? = null
        private set
    var isRateLimited: Boolean = false
        private set
    var intervalMs: Long = ForegroundRefresh.INTERVAL_MS
        private set

    fun onRefreshSuccess(nowMs: Long) {
        lastSyncedAtMs = nowMs
        isRateLimited = false
        intervalMs = ForegroundRefresh.INTERVAL_MS
    }

    fun onRefreshFailure(rateLimited: Boolean) {
        if (!rateLimited) return
        isRateLimited = true
        intervalMs = ForegroundRefresh.nextIntervalMs(intervalMs, rateLimited = true)
    }

    fun resetBackoff() {
        intervalMs = ForegroundRefresh.INTERVAL_MS
    }

    fun onNetworkChange() {
        isRateLimited = false
        intervalMs = ForegroundRefresh.INTERVAL_MS
    }

    fun clearSession() {
        lastSyncedAtMs = null
        isRateLimited = false
        intervalMs = ForegroundRefresh.INTERVAL_MS
    }
}
