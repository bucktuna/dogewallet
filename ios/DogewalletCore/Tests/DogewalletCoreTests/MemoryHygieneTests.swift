import XCTest
@testable import DogewalletCore

final class MemoryHygieneTests: XCTestCase {
    private let mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"

    func testWalletAccountDescriptionsRedactSecrets() throws {
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        let privateKeyHex = Hex.encode(account.privateKey)
        let wif = account.wif
        let described = String(describing: account)
        let reflected = String(reflecting: account)
        for text in [described, reflected] {
            XCTAssertFalse(text.contains(account.mnemonic))
            XCTAssertFalse(text.contains(privateKeyHex))
            XCTAssertFalse(text.contains(wif))
            XCTAssertTrue(text.contains(account.address))
        }
    }

    func testWipeZeroesPrivateKeyBuffer() throws {
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        XCTAssertFalse(account.privateKeyBytes.isZeroed)
        account.wipe()
        XCTAssertTrue(account.privateKeyBytes.isZeroed)
        XCTAssertTrue(account.privateKey.isEmpty || account.privateKey.allSatisfy { $0 == 0 })
    }
}
