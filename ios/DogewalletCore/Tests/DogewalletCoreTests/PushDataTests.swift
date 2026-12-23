import XCTest
@testable import DogewalletCore

final class PushDataTests: XCTestCase {
    func testWritePushDataCanonicalOpcodes() {
        assertPush(count: 0, prefix: [0x00])
        assertPush(count: 33, prefix: [33])
        assertPush(count: 72, prefix: [72])
        assertPush(count: 76, prefix: [0x4c, 76])
        assertPush(count: 256, prefix: [0x4d, 0x00, 0x01])
    }

    private func assertPush(count: Int, prefix: [UInt8]) {
        let payload = Data(repeating: 0xab, count: count)
        var encoded = Data()
        DogecoinTransaction.writePushData(&encoded, payload)
        XCTAssertEqual(Array(encoded.prefix(prefix.count)), prefix)
        XCTAssertEqual(encoded.count, prefix.count + count)
        if count > 0 {
            XCTAssertEqual(Data(encoded.suffix(count)), payload)
        }
    }
}
