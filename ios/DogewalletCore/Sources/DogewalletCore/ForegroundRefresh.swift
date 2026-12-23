import Foundation

/// Foreground Home refresh cadence. The interval sits inside the 45–60s window,
/// and resume refreshes are skipped when a refresh already ran recently.
public enum ForegroundRefresh {
    public static let intervalNanoseconds: UInt64 = 50_000_000_000
    public static let maxIntervalNanoseconds: UInt64 = 300_000_000_000
    public static let resumeThrottle: TimeInterval = 5

    public static func shouldRefreshOnResume(
        lastRefreshAt: Date?,
        now: Date = Date(),
        isRateLimited: Bool = false
    ) -> Bool {
        guard let lastRefreshAt else { return true }
        let elapsed = now.timeIntervalSince(lastRefreshAt)
        if elapsed < resumeThrottle { return false }
        // After the 5s throttle, resume always refreshes. A previous 429 is an
        // extra reason not to skip, so Home does not stay stale after reopen.
        return isRateLimited || elapsed >= resumeThrottle
    }

    public static func nextIntervalNanoseconds(current: UInt64, rateLimited: Bool) -> UInt64 {
        if !rateLimited { return intervalNanoseconds }
        let base = current < intervalNanoseconds ? intervalNanoseconds : current
        let doubled = base > maxIntervalNanoseconds / 2 ? maxIntervalNanoseconds : base * 2
        return min(doubled, maxIntervalNanoseconds)
    }
}
