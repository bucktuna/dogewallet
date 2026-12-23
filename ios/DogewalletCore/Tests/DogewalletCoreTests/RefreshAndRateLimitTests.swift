import XCTest
@testable import DogewalletCore

final class RefreshAndRateLimitTests: XCTestCase {
    func testDetectsHTTP429Messages() {
        XCTAssertTrue(HTTPRateLimit.isRateLimited("HTTP 429 from wallet API: rate limit exceeded"))
        XCTAssertFalse(HTTPRateLimit.isRateLimited("HTTP 400 from wallet API: fee too low"))
        XCTAssertFalse(HTTPRateLimit.isRateLimited(nil))
    }

    func testRefreshErrorSurfacesRateLimitAndNetworkReasons() {
        XCTAssertEqual(
            RefreshError.message(WalletError.network("HTTP 429 from wallet API: Limits reached.")),
            "Could not refresh: Dogecoin API rate limit reached. HTTP 429 from wallet API: Limits reached."
        )
        XCTAssertEqual(
            RefreshError.message(WalletError.network("HTTP 503 from wallet API: upstream unavailable")),
            "Could not refresh from the Dogecoin API: HTTP 503 from wallet API: upstream unavailable"
        )
    }
}
