import XCTest
@testable import DogewalletCore

final class BackupQuizTests: XCTestCase {
    private let mnemonic = "abandon ability able about above absent absorb abstract absurd abuse access accident"

    func testPositionsAreDistinctSortedAndInRange() {
        for _ in 0..<40 {
            let positions = BackupQuiz.positions()
            XCTAssertEqual(positions.count, 3)
            XCTAssertEqual(positions, positions.sorted())
            XCTAssertEqual(Set(positions).count, 3)
            XCTAssertTrue(positions.allSatisfy { (1...12).contains($0) })
        }
    }

    func testExactMatchPasses() {
        XCTAssertTrue(
            BackupQuiz.verify(
                mnemonic: mnemonic,
                positions: [2, 7, 11],
                answers: ["ability", "absorb", "access"]
            )
        )
    }

    func testTrimmedMixedCasePasses() {
        XCTAssertTrue(
            BackupQuiz.verify(
                mnemonic: mnemonic,
                positions: [2, 7, 11],
                answers: ["  Ability ", "ABSORB", "Access\n"]
            )
        )
    }

    func testWrongOrMissingWordFails() {
        XCTAssertFalse(
            BackupQuiz.verify(
                mnemonic: mnemonic,
                positions: [2, 7, 11],
                answers: ["ability", "wrong", "access"]
            )
        )
        XCTAssertFalse(
            BackupQuiz.verify(
                mnemonic: mnemonic,
                positions: [2, 7, 11],
                answers: ["ability", "   ", "access"]
            )
        )
        XCTAssertFalse(
            BackupQuiz.verify(
                mnemonic: mnemonic,
                positions: [2, 7, 11],
                answers: ["ability", "absorb"]
            )
        )
    }
}
