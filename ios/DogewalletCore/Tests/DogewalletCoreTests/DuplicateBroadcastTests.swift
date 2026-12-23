import XCTest
@testable import DogewalletCore

final class DuplicateBroadcastTests: XCTestCase {
    private let rawHex =
        "01000000011111111111111111111111111111111111111111111111111111111111111111000000006b483045022100a0904019a8441bb05a94f695bc1a07b277d2ca1d40a5ee9094b8639c084693ae0220653c6466e39265699fed484c17ed1fdbd10455e121381ac7e92b07db30e8e557012102cc6b0dc33aabcf3a23643e5e2919a80c50fb3dd2129ce409bbc5f0d4643d05e0ffffffff0200ca9a3b000000001976a9143bf96544e911ca728f5fabf5a4f3b65deab684c488ac30b567ee000000001976a9144a483568665dcdfa68dd58a1f62893448a64333988ac00000000"
    private let txid = "cacd8bcc8018d7e80ef9e215dfdded93d98b0652d3c8e5775230475fc3166e32"

    func testBlockCypherAlreadyExistsReturnsComputedTxid() async throws {
        let message = HTTPErrorBody.message(
            code: 400,
            body: #"{"error":"Error validating transaction: Transaction with hash \#(txid) already exists."}"#
        )
        let client = BlockCypherClient(
            baseURL: "https://api.blockcypher.com/v1/doge/main",
            transport: FailingTransport(message: message)
        )
        let broadcastTxid = try await client.broadcast(rawTxHex: rawHex)
        XCTAssertEqual(broadcastTxid, txid)
    }

    func testBlockCypherFeeTooLowStillThrowsSanitizedMessage() async {
        let message = HTTPErrorBody.message(
            code: 400,
            body: #"{"error":"Error validating transaction: Transaction fee too low"}"#
        )
        let client = BlockCypherClient(
            baseURL: "https://api.blockcypher.com/v1/doge/main",
            transport: FailingTransport(message: message)
        )
        do {
            _ = try await client.broadcast(rawTxHex: rawHex)
            XCTFail("fee-too-low broadcast should throw")
        } catch {
            XCTAssertEqual(
                error.localizedDescription,
                "HTTP 400 from wallet API: Error validating transaction: Transaction fee too low"
            )
        }
    }

    func testEsploraAlreadyKnownReturnsComputedTxid() async throws {
        let message = HTTPErrorBody.message(code: 400, body: "txn-already-known")
        let client = EsploraClient(baseURL: "https://example.com", transport: FailingTransport(message: message))
        let broadcastTxid = try await client.broadcast(rawTxHex: rawHex)
        XCTAssertEqual(broadcastTxid, txid)
    }

    func testConflictingHashIsNotTreatedAsSuccess() async {
        let other = String(repeating: "ab", count: 32)
        let message = HTTPErrorBody.message(
            code: 400,
            body: #"{"error":"Error validating transaction: Transaction with hash \#(other) already exists."}"#
        )
        let client = BlockCypherClient(
            baseURL: "https://api.blockcypher.com/v1/doge/main",
            transport: FailingTransport(message: message)
        )
        do {
            _ = try await client.broadcast(rawTxHex: rawHex)
            XCTFail("a different existing hash should still throw")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(other))
            XCTAssertTrue(error.localizedDescription.contains("already exists"))
        }
    }
}

private struct FailingTransport: HTTPTransport {
    let message: String

    func get(url: URL) async throws -> Data {
        throw WalletError.network("GET should not be used during broadcast")
    }

    func post(url: URL, body: Data, contentType: String) async throws -> Data {
        throw WalletError.network(message)
    }
}
