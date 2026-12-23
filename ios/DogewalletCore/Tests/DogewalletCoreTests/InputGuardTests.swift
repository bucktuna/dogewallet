import XCTest
@testable import DogewalletCore

final class InputGuardTests: XCTestCase {
    private let mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
    private let address = "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"

    func testAmountParserRejectsUnsafeStringsAndKeepsValidOnes() throws {
        XCTAssertEqual(try Amount.parseDoge("1"), 100_000_000)
        XCTAssertEqual(try Amount.parseDoge("0.5"), 50_000_000)
        XCTAssertEqual(try Amount.parseDoge("12.34567890"), 1_234_567_890)

        XCTAssertThrowsError(try Amount.parseDoge(""))
        XCTAssertThrowsError(try Amount.parseDoge("   "))
        XCTAssertThrowsError(try Amount.parseDoge("+1"))
        XCTAssertThrowsError(try Amount.parseDoge("-1"))
        XCTAssertThrowsError(try Amount.parseDoge("0"))
        XCTAssertThrowsError(try Amount.parseDoge("1e5"))
        XCTAssertThrowsError(try Amount.parseDoge("1.2.3"))
        XCTAssertThrowsError(try Amount.parseDoge("1.123456789"))
        XCTAssertThrowsError(try Amount.parseDoge("١"))
        XCTAssertThrowsError(try Amount.parseDoge("1\u{0007}"))
    }

    func testAddressURLAndMnemonicGuards() throws {
        XCTAssertNoThrow(try DogecoinAddress.decode(address, expected: .mainnet))
        XCTAssertThrowsError(try DogecoinAddress.decode(address + "\u{0007}", expected: .mainnet))
        XCTAssertThrowsError(try DogecoinAddress.decode(String(repeating: "D", count: 129), expected: .mainnet))
        XCTAssertThrowsError(
            try DogecoinAddress.parsePaymentURI("dogecoin:\(address)\u{0007}", network: .mainnet)
        )
        XCTAssertThrowsError(
            try DogecoinAddress.parsePaymentURI(String(repeating: "a", count: 2049), network: .mainnet)
        )

        XCTAssertEqual(try ApiURL.requireHttps("https://example.com"), "https://example.com")
        XCTAssertThrowsError(try ApiURL.requireHttps("https://example.com/\u{0007}"))
        XCTAssertThrowsError(try ApiURL.requireHttps("https://example.com/" + String(repeating: "a", count: 2048)))

        XCTAssertTrue(Bip39.validate(mnemonic))
        XCTAssertTrue(Bip39.validate(mnemonic.replacingOccurrences(of: " ", with: "\n")))
        XCTAssertFalse(Bip39.validate(mnemonic + "\u{0007}"))
        XCTAssertFalse(Bip39.validate(String(repeating: "abandon ", count: 300)))
    }

    func testTransactionBuilderRejectsEmptyAndInvalidOutputs() throws {
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        let script = try DogecoinAddress.p2pkhScript(hash160: Hashes.hash160(account.publicKeyCompressed))
        let input = UnsignedInput(
            txid: String(repeating: "11", count: 32),
            vout: 0,
            valueKoinu: 2_000_000_000,
            scriptPubKey: script
        )

        XCTAssertThrowsError(
            try DogecoinTransaction.buildAndSign(
                inputs: [],
                outputs: [TxOutput(valueKoinu: 1_000_000_000, scriptPubKey: script)],
                privateKey: account.privateKey,
                publicKeyCompressed: account.publicKeyCompressed
            )
        )
        XCTAssertThrowsError(
            try DogecoinTransaction.buildAndSign(
                inputs: [input],
                outputs: [],
                privateKey: account.privateKey,
                publicKeyCompressed: account.publicKeyCompressed
            )
        )
        XCTAssertThrowsError(
            try DogecoinTransaction.buildAndSign(
                inputs: [input],
                outputs: [TxOutput(valueKoinu: 0, scriptPubKey: script)],
                privateKey: account.privateKey,
                publicKeyCompressed: account.publicKeyCompressed
            )
        )
        XCTAssertThrowsError(
            try DogecoinTransaction.buildAndSign(
                inputs: [input],
                outputs: [TxOutput(valueKoinu: 1_000_000_000, scriptPubKey: Data())],
                privateKey: account.privateKey,
                publicKeyCompressed: account.publicKeyCompressed
            )
        )
    }
}
