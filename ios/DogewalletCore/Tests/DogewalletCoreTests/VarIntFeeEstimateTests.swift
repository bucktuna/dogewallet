import XCTest
@testable import DogewalletCore

final class VarIntFeeEstimateTests: XCTestCase {
    func testVarIntSizeBoundaries() {
        XCTAssertEqual(CoinSelection.varIntSize(1), 1)
        XCTAssertEqual(CoinSelection.varIntSize(252), 1)
        XCTAssertEqual(CoinSelection.varIntSize(253), 3)
        XCTAssertEqual(CoinSelection.varIntSize(0xFFFF), 3)
        XCTAssertEqual(CoinSelection.varIntSize(0x1_0000), 5)
    }

    func testEstimatedSizeAndFeeAtOneTwoHundredFiftyTwoAndTwoHundredFiftyThreeInputs() throws {
        try assertEstimate(inputCount: 1, outputCount: 1, expectedSize: 192)
        try assertEstimate(inputCount: 252, outputCount: 1, expectedSize: 37_340)
        try assertEstimate(inputCount: 253, outputCount: 1, expectedSize: 37_490)

        let size252 = CoinSelection.estimateSize(inputCount: 252, outputCount: 1)
        let size253 = CoinSelection.estimateSize(inputCount: 253, outputCount: 1)
        XCTAssertEqual(size253, size252 + CoinSelection.p2pkhInputSizeBytes + 2)
        XCTAssertEqual(
            try Amount.estimateFee(inputCount: 253, outputCount: 1),
            try Amount.estimateFee(inputCount: 252, outputCount: 1) + Int64(CoinSelection.p2pkhInputSizeBytes + 2) * Amount.feeKoinuPerByte
        )
    }

    private func assertEstimate(inputCount: Int, outputCount: Int, expectedSize: Int) throws {
        XCTAssertEqual(CoinSelection.estimateSize(inputCount: inputCount, outputCount: outputCount), expectedSize)
        XCTAssertEqual(Amount.estimateSize(inputCount: inputCount, outputCount: outputCount), expectedSize)
        XCTAssertEqual(
            try Amount.estimateFee(inputCount: inputCount, outputCount: outputCount),
            Int64(expectedSize) * Amount.feeKoinuPerByte
        )
    }
}
