import XCTest
@testable import DogewalletCore

final class Bip21AmountTests: XCTestCase {
    private let address = "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"

    func testValidSingleAmountPasses() throws {
        let parsed = try DogecoinAddress.parsePaymentURI("dogecoin:\(address)?amount=1.25", network: .mainnet)
        XCTAssertEqual(parsed.address, address)
        XCTAssertEqual(parsed.amountKoinu, 125_000_000)
    }

    func testDuplicateAmountIsRejected() {
        XCTAssertThrowsError(
            try DogecoinAddress.parsePaymentURI("dogecoin:\(address)?amount=1&amount=100", network: .mainnet)
        ) { error in
            XCTAssertEqual(error as? WalletError, .duplicatePaymentAmount)
        }
    }

    func testMixedCaseDuplicateAmountIsRejected() {
        XCTAssertThrowsError(
            try DogecoinAddress.parsePaymentURI("dogecoin:\(address)?amount=1&AMOUNT=100", network: .mainnet)
        ) { error in
            XCTAssertEqual(error as? WalletError, .duplicatePaymentAmount)
        }
    }

    func testEmptyOrInvalidAmountIsRejected() {
        XCTAssertThrowsError(
            try DogecoinAddress.parsePaymentURI("dogecoin:\(address)?amount=", network: .mainnet)
        ) { error in
            XCTAssertEqual(error as? WalletError, .invalidAmount)
        }
        XCTAssertThrowsError(
            try DogecoinAddress.parsePaymentURI("dogecoin:\(address)?amount=abc", network: .mainnet)
        ) { error in
            XCTAssertEqual(error as? WalletError, .invalidAmount)
        }
        XCTAssertThrowsError(
            try DogecoinAddress.parsePaymentURI("dogecoin:\(address)?amount=10000000001", network: .mainnet)
        ) { error in
            XCTAssertEqual(error as? WalletError, .invalidAmount)
        }
    }
}
