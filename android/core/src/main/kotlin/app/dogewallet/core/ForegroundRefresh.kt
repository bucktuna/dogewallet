package app.dogewallet.core

/**
 * Foreground Home refresh cadence. The interval sits inside the 45–60s window,
 * and resume refreshes are skipped when a refresh already ran recently.
 */
object ForegroundRefresh {
    const val INTERVAL_MS = 50_000L
    const val RESUME_THROTTLE_MS = 5_000L

    fun shouldRefreshOnResume(lastRefreshAtMs: Long?, nowMs: Long): Boolean {
        if (lastRefreshAtMs == null) return true
        return nowMs - lastRefreshAtMs >= RESUME_THROTTLE_MS
    }
}
