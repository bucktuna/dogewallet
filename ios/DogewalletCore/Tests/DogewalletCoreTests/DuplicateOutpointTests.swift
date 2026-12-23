import XCTest
@testable import DogewalletCore

final class DuplicateOutpointTests: XCTestCase {
    private let mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"

    func testCoinSelectionRejectsDuplicateOutpoints() {
        let duplicate = [
            UTXO(txid: String(repeating: "aa", count: 32), vout: 0, valueKoinu: 2_000_000_000),
            UTXO(txid: String(repeating: "aa", count: 32), vout: 0, valueKoinu: 2_000_000_000),
        ]
        XCTAssertThrowsError(try CoinSelection.plan(utxos: duplicate, amountKoinu: 1_000_000_000, sendMax: false)) { error in
            XCTAssertEqual(error as? WalletError, .duplicateOutpoint)
        }
    }

    func testCoinSelectionRejectsCaseInsensitiveTxidDuplicates() {
        let duplicate = [
            UTXO(txid: String(repeating: "AA", count: 32), vout: 1, valueKoinu: 2_000_000_000),
            UTXO(txid: String(repeating: "aa", count: 32), vout: 1, valueKoinu: 3_000_000_000),
        ]
        XCTAssertThrowsError(try CoinSelection.plan(utxos: duplicate, amountKoinu: nil, sendMax: true)) { error in
            XCTAssertEqual(error as? WalletError, .duplicateOutpoint)
        }
    }

    func testSigningRejectsDuplicateOutpoints() throws {
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        let changeScript = try DogecoinAddress.p2pkhScript(hash160: Hashes.hash160(account.publicKeyCompressed))
        let inputs = [
            UnsignedInput(txid: String(repeating: "bb", count: 32), vout: 0, valueKoinu: 2_000_000_000, scriptPubKey: changeScript),
            UnsignedInput(txid: String(repeating: "BB", count: 32), vout: 0, valueKoinu: 2_000_000_000, scriptPubKey: changeScript),
        ]
        let outputs = [TxOutput(valueKoinu: 3_000_000_000, scriptPubKey: changeScript)]
        XCTAssertThrowsError(
            try DogecoinTransaction.buildAndSign(
                inputs: inputs,
                outputs: outputs,
                privateKey: account.privateKey,
                publicKeyCompressed: account.publicKeyCompressed
            )
        ) { error in
            XCTAssertEqual(error as? WalletError, .duplicateOutpoint)
        }
    }

    func testSpendServiceRejectsDuplicateSelectedOutpoints() throws {
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        let preview = SendPreview(
            recipient: account.address,
            amountKoinu: 1_000_000_000,
            feeKoinu: 300_000,
            changeKoinu: 0,
            sendMax: false,
            plan: SpendPlan(
                selected: [
                    UTXO(txid: String(repeating: "cc", count: 32), vout: 2, valueKoinu: 1_000_000_000),
                    UTXO(txid: String(repeating: "CC", count: 32), vout: 2, valueKoinu: 1_000_000_000),
                ],
                amountKoinu: 1_000_000_000,
                feeKoinu: 300_000,
                changeKoinu: 0,
                sendMax: false
            ),
            highFeeWarning: false
        )
        XCTAssertThrowsError(try SpendService.sign(account: account, preview: preview)) { error in
            XCTAssertEqual(error as? WalletError, .duplicateOutpoint)
        }
    }

    func testMultiInputSigningUsesDistinctIndexes() throws {
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        let preview = try SpendService.preview(
            account: account,
            utxos: [
                UTXO(txid: String(repeating: "11", count: 32), vout: 0, valueKoinu: 3_000_000_000),
                UTXO(txid: String(repeating: "22", count: 32), vout: 1, valueKoinu: 2_000_000_000),
            ],
            recipient: account.address,
            amountKoinu: nil,
            sendMax: true
        )
        let signed = try SpendService.sign(account: account, preview: preview)
        let parsed = try TransactionParser.parse(rawHex: signed.rawHex)
        XCTAssertEqual(parsed.inputs.count, 2)

        let changeScript = try DogecoinAddress.p2pkhScript(hash160: Hashes.hash160(account.publicKeyCompressed))
        let unsigned = preview.plan.selected.map {
            UnsignedInput(txid: $0.txid, vout: $0.vout, valueKoinu: $0.valueKoinu, scriptPubKey: changeScript)
        }
        let sighash0 = try DogecoinTransaction.signatureHash(inputs: unsigned, outputs: parsed.outputs, inputIndex: 0)
        let sighash1 = try DogecoinTransaction.signatureHash(inputs: unsigned, outputs: parsed.outputs, inputIndex: 1)
        XCTAssertNotEqual(sighash0, sighash1)

        for (index, input) in parsed.inputs.enumerated() {
            let der = derSignature(input.scriptSig)
            let sighash = try DogecoinTransaction.signatureHash(inputs: unsigned, outputs: parsed.outputs, inputIndex: index)
            XCTAssertTrue(Secp256k1.verifyDigest(publicKeyCompressed: account.publicKeyCompressed, digest: sighash, derSignature: der))
            let other = try DogecoinTransaction.signatureHash(inputs: unsigned, outputs: parsed.outputs, inputIndex: 1 - index)
            XCTAssertFalse(Secp256k1.verifyDigest(publicKeyCompressed: account.publicKeyCompressed, digest: other, derSignature: der))
        }
    }

    private func derSignature(_ scriptSig: Data) -> Data {
        let bytes = [UInt8](scriptSig)
        let sigLen = Int(bytes[0])
        return Data(bytes[1..<sigLen])
    }
}
