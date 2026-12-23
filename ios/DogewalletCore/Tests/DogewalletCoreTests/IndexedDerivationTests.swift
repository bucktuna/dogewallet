import XCTest
@testable import DogewalletCore

final class IndexedDerivationTests: XCTestCase {
    private let mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"

    func testDefaultIndexMatchesExistingVector() throws {
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        XCTAssertEqual(account.derivationPath, "m/44'/3'/0'/0/0")
        XCTAssertEqual(account.address, "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC")

        let explicit = try WalletFactory.account(from: mnemonic, network: .mainnet, change: 0, addressIndex: 0)
        XCTAssertEqual(explicit.address, account.address)
        XCTAssertEqual(explicit.derivationPath, account.derivationPath)
    }

    func testAddressIndexAndChangeDeriveDistinctValidAddresses() throws {
        let receive0 = try WalletFactory.account(from: mnemonic, network: .mainnet, change: 0, addressIndex: 0)
        let receive1 = try WalletFactory.account(from: mnemonic, network: .mainnet, change: 0, addressIndex: 1)
        let change1 = try WalletFactory.account(from: mnemonic, network: .mainnet, change: 1, addressIndex: 0)

        XCTAssertEqual(receive1.derivationPath, "m/44'/3'/0'/0/1")
        XCTAssertEqual(change1.derivationPath, "m/44'/3'/0'/1/0")
        XCTAssertTrue(DogecoinAddress.isValid(receive1.address, network: .mainnet))
        XCTAssertTrue(DogecoinAddress.isValid(change1.address, network: .mainnet))
        XCTAssertNotEqual(receive1.address, receive0.address)
        XCTAssertNotEqual(change1.address, receive0.address)
        XCTAssertNotEqual(change1.address, receive1.address)
    }

    func testHardenedIndicesAreRejected() {
        XCTAssertThrowsError(
            try WalletFactory.account(from: mnemonic, network: .mainnet, change: 0, addressIndex: 0x8000_0000)
        ) { error in
            XCTAssertEqual(error as? WalletError, .invalidDerivationIndex)
        }
        XCTAssertThrowsError(
            try WalletFactory.account(from: mnemonic, network: .mainnet, change: 0x8000_0000, addressIndex: 0)
        ) { error in
            XCTAssertEqual(error as? WalletError, .invalidDerivationIndex)
        }
    }
}
