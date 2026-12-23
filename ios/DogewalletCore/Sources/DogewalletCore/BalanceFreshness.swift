import Foundation

/// Tiny Home caption under the balance. Relative times use whole minutes and
/// never trigger a network call.
public enum BalanceFreshness {
    public static func label(
        isRefreshing: Bool,
        isRateLimited: Bool,
        lastSyncedAt: Date?,
        now: Date = Date()
    ) -> String? {
        if isRefreshing { return "Refreshing..." }
        if isRateLimited { return "Waiting on API, retrying..." }
        guard let lastSyncedAt else { return nil }
        let age = max(0, now.timeIntervalSince(lastSyncedAt))
        let minutes = Int(age / 60)
        switch minutes {
        case ..<1:
            return "Updated just now"
        case 1:
            return "Updated 1m ago"
        case 2..<60:
            return "Updated \(minutes)m ago"
        default:
            return "Updated >1h ago"
        }
    }
}

/// Tracks the last successful balance sync, HTTP 429 state, and the foreground
/// refresh interval. Unlock, resume, and manual refresh reset the interval so a
/// previous rate-limit backoff cannot trap Home in a multi-minute sleep.
public final class BalanceSyncStatus: @unchecked Sendable {
    public private(set) var lastSyncedAt: Date?
    public private(set) var isRateLimited = false
    public private(set) var intervalNanoseconds = ForegroundRefresh.intervalNanoseconds

    public init() {}

    public func onRefreshSuccess(now: Date = Date()) {
        lastSyncedAt = now
        isRateLimited = false
        intervalNanoseconds = ForegroundRefresh.intervalNanoseconds
    }

    public func onRefreshFailure(rateLimited: Bool) {
        guard rateLimited else { return }
        isRateLimited = true
        intervalNanoseconds = ForegroundRefresh.nextIntervalNanoseconds(
            current: intervalNanoseconds,
            rateLimited: true
        )
    }

    public func resetBackoff() {
        intervalNanoseconds = ForegroundRefresh.intervalNanoseconds
    }

    public func onNetworkChange() {
        isRateLimited = false
        intervalNanoseconds = ForegroundRefresh.intervalNanoseconds
    }

    public func clearSession() {
        lastSyncedAt = nil
        isRateLimited = false
        intervalNanoseconds = ForegroundRefresh.intervalNanoseconds
    }
}
