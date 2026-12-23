import XCTest
@testable import DogewalletCore

final class Secp256k1BlindingTests: XCTestCase {
    func testCSPRNGSeedIsThirtyTwoNonZeroDistinctBytesAcrossCalls() {
        let first = Secp256k1.randomBlindingSeed()
        let second = Secp256k1.randomBlindingSeed()
        XCTAssertEqual(first.count, 32)
        XCTAssertEqual(second.count, 32)
        XCTAssertTrue(first.contains { $0 != 0 })
        XCTAssertTrue(second.contains { $0 != 0 })
        XCTAssertNotEqual(first, second)
    }

    func testZeroSeedClearsBuffer() {
        var seed = Secp256k1.randomBlindingSeed()
        Secp256k1.zeroSeed(&seed)
        XCTAssertEqual(seed, [UInt8](repeating: 0, count: 32))
    }

    func testSigningAndVerificationStillPass() throws {
        let mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        let digest = Data(repeating: 0x42, count: 32)
        let der = try Secp256k1.signDigest(privateKey: account.privateKey, digest: digest)
        XCTAssertTrue(
            Secp256k1.verifyDigest(
                publicKeyCompressed: account.publicKeyCompressed,
                digest: digest,
                derSignature: der
            )
        )
        XCTAssertFalse(
            Secp256k1.verifyDigest(
                publicKeyCompressed: account.publicKeyCompressed,
                digest: Data(repeating: 0x43, count: 32),
                derSignature: der
            )
        )
    }
}
