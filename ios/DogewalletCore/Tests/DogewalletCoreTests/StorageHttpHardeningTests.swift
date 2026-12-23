import XCTest
@testable import DogewalletCore

final class StorageHttpHardeningTests: XCTestCase {
    func testHttpsURLValidationAcceptsValidHostsAndRejectsUnsafeSchemes() throws {
        XCTAssertEqual(
            try ApiURL.requireHttps("https://api.blockcypher.com/v1/doge/main/"),
            "https://api.blockcypher.com/v1/doge/main"
        )
        XCTAssertEqual(try ApiURL.requireHttps("  https://example.com  "), "https://example.com")
        XCTAssertThrowsError(try ApiURL.requireHttps("http://example.com"))
        XCTAssertThrowsError(try ApiURL.requireHttps("https://"))
        XCTAssertThrowsError(try ApiURL.requireHttps("https:///path"))
        XCTAssertThrowsError(try ApiURL.requireHttps("file:///tmp/wallet"))
        XCTAssertThrowsError(try ApiURL.requireHttps("javascript:alert(1)"))
        XCTAssertThrowsError(try ApiURL.requireHttps("not a url"))
    }

    func testBoundedHTTPResponseAcceptsPayloadWithinLimitAndRejectsOverflow() throws {
        let within = Data(repeating: 7, count: 32)
        try HTTPResponseLimit.requireContentLength(Int64(within.count), maxBytes: 32)
        try HTTPResponseLimit.requireBody(within, maxBytes: 32)
        var buffer = Data()
        try HTTPResponseLimit.append(within, onto: &buffer, maxBytes: 32)
        XCTAssertEqual(buffer, within)

        XCTAssertThrowsError(try HTTPResponseLimit.requireContentLength(33, maxBytes: 32))
        XCTAssertThrowsError(try HTTPResponseLimit.requireBody(Data(repeating: 1, count: 33), maxBytes: 32))
        XCTAssertThrowsError(try HTTPResponseLimit.append(Data(repeating: 1, count: 33), onto: &buffer, maxBytes: 32))
    }
}
