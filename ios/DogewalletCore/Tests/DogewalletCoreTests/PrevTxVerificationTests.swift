import XCTest
@testable import DogewalletCore

final class PrevTxVerificationTests: XCTestCase {
    private let rawHex = "01000000011111111111111111111111111111111111111111111111111111111111111111000000006b483045022100a0904019a8441bb05a94f695bc1a07b277d2ca1d40a5ee9094b8639c084693ae0220653c6466e39265699fed484c17ed1fdbd10455e121381ac7e92b07db30e8e557012102cc6b0dc33aabcf3a23643e5e2919a80c50fb3dd2129ce409bbc5f0d4643d05e0ffffffff0200ca9a3b000000001976a9143bf96544e911ca728f5fabf5a4f3b65deab684c488ac30b567ee000000001976a9144a483568665dcdfa68dd58a1f62893448a64333988ac00000000"
    private let txid = "cacd8bcc8018d7e80ef9e215dfdded93d98b0652d3c8e5775230475fc3166e32"
    private let walletScriptHex = "76a9144a483568665dcdfa68dd58a1f62893448a64333988ac"
    private let changeValue: Int64 = 3_999_774_000

    func testValidPrevTxVerification() throws {
        let parsed = try TransactionParser.parse(rawHex: rawHex)
        XCTAssertEqual(parsed.txid, txid)
        XCTAssertEqual(parsed.outputs.count, 2)
        XCTAssertEqual(parsed.outputs[1].valueKoinu, changeValue)
        XCTAssertEqual(Hex.encode(parsed.outputs[1].scriptPubKey), walletScriptHex)

        let utxo = UTXO(txid: txid, vout: 1, valueKoinu: changeValue, scriptPubKeyHex: walletScriptHex)
        try UtxoVerifier.verify(utxo: utxo, rawHex: rawHex, expectedScript: try Hex.decode(walletScriptHex))
    }

    func testTamperedValueKoinuRejected() throws {
        let utxo = UTXO(txid: txid, vout: 1, valueKoinu: changeValue + 1)
        XCTAssertThrowsError(try UtxoVerifier.verify(utxo: utxo, rawHex: rawHex, expectedScript: try Hex.decode(walletScriptHex)))
    }

    func testMismatchedTxHashRejected() throws {
        var tampered = rawHex
        tampered.replaceSubrange(tampered.index(tampered.startIndex, offsetBy: 20)..<tampered.index(tampered.startIndex, offsetBy: 22), with: "00")
        let utxo = UTXO(txid: txid, vout: 1, valueKoinu: changeValue)
        XCTAssertThrowsError(try UtxoVerifier.verify(utxo: utxo, rawHex: tampered, expectedScript: try Hex.decode(walletScriptHex)))
    }

    func testMismatchedScriptPubKeyRejected() throws {
        let utxo = UTXO(txid: txid, vout: 0, valueKoinu: 1_000_000_000)
        XCTAssertThrowsError(try UtxoVerifier.verify(utxo: utxo, rawHex: rawHex, expectedScript: try Hex.decode(walletScriptHex)))
    }

    func testOutOfRangeVoutRejected() throws {
        let utxo = UTXO(txid: txid, vout: 2, valueKoinu: changeValue)
        XCTAssertThrowsError(try UtxoVerifier.verify(utxo: utxo, rawHex: rawHex, expectedScript: try Hex.decode(walletScriptHex)))
    }

    func testFeeAboveMaxRejected() throws {
        let account = try WalletFactory.account(
            from: "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about",
            network: .mainnet
        )
        let huge = Amount.maxTxFeeKoinu + 2_000_000_000
        let preview = SendPreview(
            recipient: account.address,
            amountKoinu: 1_000_000_000,
            feeKoinu: huge,
            changeKoinu: 0,
            sendMax: false,
            plan: SpendPlan(
                selected: [UTXO(txid: String(repeating: "11", count: 32), vout: 0, valueKoinu: 1_000_000_000 + huge)],
                amountKoinu: 1_000_000_000,
                feeKoinu: huge,
                changeKoinu: 0,
                sendMax: false
            ),
            highFeeWarning: true
        )
        XCTAssertThrowsError(try SpendService.sign(account: account, preview: preview))
        XCTAssertThrowsError(try Amount.requireFeeWithinCap(Amount.maxTxFeeKoinu + 1))
    }

    func testHighFeeWarningDetection() {
        XCTAssertFalse(Amount.isHighFee(feeKoinu: 226_000, sizeBytes: 226))
        XCTAssertTrue(Amount.isHighFee(feeKoinu: Amount.highTxFeeKoinu, sizeBytes: 226))
        XCTAssertTrue(Amount.isHighFee(feeKoinu: 1_001_000_000, sizeBytes: 1_000))
        XCTAssertFalse(Amount.isHighFee(feeKoinu: 99_999_999, sizeBytes: 10_000))
    }
}
