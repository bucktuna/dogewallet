import Foundation

public enum RefreshError {
    public static func message(_ error: Error) -> String {
        let detail = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        if HTTPRateLimit.isRateLimited(detail) {
            return "Could not refresh: Dogecoin API rate limit reached. \(detail)"
        }
        if !detail.isEmpty {
            return "Could not refresh from the Dogecoin API: \(detail)"
        }
        return "Could not refresh from the Dogecoin API."
    }
}
