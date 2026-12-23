package app.dogewallet.core

import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Tiny Home caption under the balance. After a successful sync it shows the
 * local clock time so each refresh tick is visible.
 */
object BalanceFreshness {
    fun label(
        isRefreshing: Boolean,
        isRateLimited: Boolean,
        lastSyncedAtMs: Long?,
        nowMs: Long,
        zoneId: ZoneId = ZoneId.systemDefault(),
        locale: Locale = Locale.getDefault(),
    ): String? {
        if (isRefreshing) return "Refreshing..."
        if (isRateLimited) return "Waiting on API, retrying..."
        val syncedAt = lastSyncedAtMs ?: return null
        val formatter = DateTimeFormatter.ofPattern("h:mm:ss a", locale).withZone(zoneId)
        return "Updated ${formatter.format(Instant.ofEpochMilli(syncedAt))}"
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
