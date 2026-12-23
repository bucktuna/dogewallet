import XCTest
@testable import DogewalletCore

final class BroadcastTxidTests: XCTestCase {
    private let local = "cacd8bcc8018d7e80ef9e215dfdded93d98b0652d3c8e5775230475fc3166e32"

    func testMatchingServerTxidReturnsLocalLowercase() throws {
        XCTAssertEqual(
            try BroadcastTxid.verifiedLocalTxid(serverTxid: local, localTxid: local),
            local
        )
        XCTAssertEqual(
            try BroadcastTxid.verifiedLocalTxid(serverTxid: "  \(local.uppercased())\n", localTxid: local.uppercased()),
            local
        )
    }

    func testMismatchedServerTxidRejected() {
        let other = String(repeating: "ab", count: 32)
        XCTAssertThrowsError(try BroadcastTxid.verifiedLocalTxid(serverTxid: other, localTxid: local)) { error in
            XCTAssertEqual(
                error as? WalletError,
                .broadcastTxidMismatch(server: other, local: local)
            )
            XCTAssertEqual(
                (error as? WalletError)?.errorDescription,
                "Broadcast txid mismatch: server returned \(other), local signed txid is \(local)."
            )
        }
    }

    func testMalformedServerTxidRejected() {
        XCTAssertThrowsError(try BroadcastTxid.verifiedLocalTxid(serverTxid: "not-a-txid", localTxid: local)) { error in
            XCTAssertEqual(error as? WalletError, .malformedBroadcastTxid)
        }
        XCTAssertThrowsError(try BroadcastTxid.verifiedLocalTxid(serverTxid: "   ", localTxid: local)) { error in
            XCTAssertEqual(error as? WalletError, .malformedBroadcastTxid)
        }
    }
}
