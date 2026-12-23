import XCTest
@testable import DogewalletCore

final class RefreshEpochTests: XCTestCase {
    func testCurrentGenerationAndNetworkAreAccepted() {
        XCTAssertTrue(
            RefreshEpoch.accepts(
                resultGeneration: 4,
                currentGeneration: 4,
                resultNetwork: "mainnet",
                currentNetwork: "mainnet"
            )
        )
    }

    func testStaleGenerationIsRejected() {
        XCTAssertFalse(
            RefreshEpoch.accepts(
                resultGeneration: 3,
                currentGeneration: 4,
                resultNetwork: "mainnet",
                currentNetwork: "mainnet"
            )
        )
    }

    func testMismatchedNetworkIsRejected() {
        XCTAssertFalse(
            RefreshEpoch.accepts(
                resultGeneration: 4,
                currentGeneration: 4,
                resultNetwork: "mainnet",
                currentNetwork: "testnet"
            )
        )
    }
}
