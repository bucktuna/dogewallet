import XCTest
@testable import DogewalletCore

final class Bip39ImportTests: XCTestCase {
    private let twelveWord = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
    private let twentyFourWord = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon art"

    func testNfcAndNfkdPassphrasesProduceTheSameSeed() throws {
        let nfc = "caf\u{00E9}"
        let nfkd = "cafe\u{0301}"
        XCTAssertNotEqual(Array(nfc.utf8), Array(nfkd.utf8))
        let nfcSeed = try Bip39.mnemonicToSeed(twelveWord, passphrase: nfc)
        let nfkdSeed = try Bip39.mnemonicToSeed(twelveWord, passphrase: nfkd)
        XCTAssertEqual(nfcSeed, nfkdSeed)
        XCTAssertEqual(nfcSeed.count, 64)
    }

    func testTwentyFourWordMnemonicValidatesAndDerivesAddress() throws {
        XCTAssertTrue(Bip39.validate(twentyFourWord))
        let entropy = try Bip39.mnemonicToEntropy(twentyFourWord)
        XCTAssertEqual(entropy.count, 32)
        let seed = try Bip39.mnemonicToSeed(twentyFourWord)
        XCTAssertEqual(seed.count, 64)
        let account = try WalletFactory.account(from: twentyFourWord, network: .mainnet)
        XCTAssertTrue(DogecoinAddress.isValid(account.address, network: .mainnet))
        XCTAssertEqual(account.mnemonic.split(separator: " ").count, 24)
    }

    func testInvalidWordCountAndBadChecksumAreRejected() {
        let thirteen = twelveWord + " abandon"
        XCTAssertFalse(Bip39.validate(thirteen))
        XCTAssertThrowsError(try Bip39.mnemonicToEntropy(thirteen))
        XCTAssertThrowsError(try Bip39.mnemonicToSeed(thirteen))

        let badChecksum = Array(repeating: "abandon", count: 12).joined(separator: " ")
        XCTAssertFalse(Bip39.validate(badChecksum))
        XCTAssertThrowsError(try Bip39.mnemonicToEntropy(badChecksum))
        XCTAssertThrowsError(try Bip39.mnemonicToSeed(badChecksum))
    }
}
