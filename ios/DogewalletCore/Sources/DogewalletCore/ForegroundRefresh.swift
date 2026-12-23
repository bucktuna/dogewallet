import Foundation

/// Foreground Home refresh cadence. The interval sits inside the 45–60s window,
/// and resume refreshes are skipped when a refresh already ran recently.
public enum ForegroundRefresh {
    public static let intervalNanoseconds: UInt64 = 50_000_000_000
    public static let resumeThrottle: TimeInterval = 5

    public static func shouldRefreshOnResume(lastRefreshAt: Date?, now: Date = Date()) -> Bool {
        guard let lastRefreshAt else { return true }
        return now.timeIntervalSince(lastRefreshAt) >= resumeThrottle
    }
}
