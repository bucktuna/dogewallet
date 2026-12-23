import Foundation

public enum HTTPRateLimit {
    public static let getRetryDelayNanoseconds: UInt64 = 1_200_000_000
    public static let postSendRefreshDelayNanoseconds: UInt64 = 1_500_000_000

    public static func isRateLimited(_ message: String?) -> Bool {
        message?.hasPrefix("HTTP 429") == true
    }
}
