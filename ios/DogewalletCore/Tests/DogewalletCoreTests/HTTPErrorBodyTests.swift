import XCTest
@testable import DogewalletCore

final class HTTPErrorBodyTests: XCTestCase {
    func testExtractsBlockCypherJSONError() {
        let body = #"{"error":"Error validating transaction: Transaction fee is too low"}"#
        XCTAssertEqual(
            HTTPErrorBody.message(code: 400, body: body),
            "HTTP 400 from wallet API: Error validating transaction: Transaction fee is too low"
        )
    }

    func testExtractsErrorsArrayAndPlainText() {
        XCTAssertEqual(
            HTTPErrorBody.extractReason(#"{"errors":["first problem",{"error":"second problem"}]}"#),
            "first problem; second problem"
        )
        XCTAssertEqual(
            HTTPErrorBody.message(code: 502, body: "upstream unavailable"),
            "HTTP 502 from wallet API: upstream unavailable"
        )
    }

    func testSanitizesControlCharactersAndCapsLength() {
        let dirty = "bad\nfee\u{0000}too\tlow" + String(repeating: "x", count: 200)
        let sanitized = HTTPErrorBody.sanitize(dirty)
        XCTAssertEqual(sanitized?.contains("\n"), false)
        XCTAssertEqual(sanitized?.contains("\u{0000}"), false)
        XCTAssertEqual(sanitized?.count, HTTPErrorBody.maxReasonChars)
        XCTAssertEqual(
            sanitized,
            "bad fee too low" + String(repeating: "x", count: HTTPErrorBody.maxReasonChars - 15)
        )
        XCTAssertNil(HTTPErrorBody.extractReason("\n\t"))
        XCTAssertEqual(HTTPErrorBody.message(code: 400, body: "   "), "HTTP 400 from wallet API")
    }
}
