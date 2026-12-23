import XCTest
@testable import DogewalletCore

final class KeychainSaveTests: XCTestCase {
    func testSuccessfulUpdateDoesNotAddOrDelete() throws {
        var added = false
        try KeychainSave.updateThenAdd(
            update: { KeychainSave.errSecSuccess },
            add: {
                added = true
                return KeychainSave.errSecSuccess
            }
        )
        XCTAssertFalse(added)
    }

    func testMissingItemAddsAfterUpdateNotFound() throws {
        var added = false
        try KeychainSave.updateThenAdd(
            update: { KeychainSave.errSecItemNotFound },
            add: {
                added = true
                return KeychainSave.errSecSuccess
            }
        )
        XCTAssertTrue(added)
    }

    func testUpdateFailureDoesNotAdd() {
        var added = false
        XCTAssertThrowsError(
            try KeychainSave.updateThenAdd(
                update: { -25293 },
                add: {
                    added = true
                    return KeychainSave.errSecSuccess
                }
            )
        ) { error in
            XCTAssertEqual(error as? KeychainSaveError, .updateFailed(-25293))
        }
        XCTAssertFalse(added)
    }

    func testAddFailureAfterMissingItemIsReported() {
        XCTAssertThrowsError(
            try KeychainSave.updateThenAdd(
                update: { KeychainSave.errSecItemNotFound },
                add: { -25299 }
            )
        ) { error in
            XCTAssertEqual(error as? KeychainSaveError, .addFailed(-25299))
        }
    }
}
