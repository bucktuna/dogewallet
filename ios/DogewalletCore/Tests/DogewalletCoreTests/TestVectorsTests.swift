import XCTest
@testable import DogewalletCore

final class TestVectorsTests: XCTestCase {
    private var vectors: [String: Any] = [:]

    override func setUpWithError() throws {
        let url = try vectorsURL()
        let data = try Data(contentsOf: url)
        vectors = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testBIP39SeedMatchesVector() throws {
        let mnemonic = try XCTUnwrap(vectors["mnemonic"] as? String)
        XCTAssertTrue(Bip39.validate(mnemonic))
        XCTAssertEqual(Hex.encode(try Bip39.mnemonicToEntropy(mnemonic)), vectors["entropy_hex"] as? String)
        XCTAssertEqual(
            Hex.encode(try Bip39.mnemonicToSeed(mnemonic, passphrase: vectors["passphrase"] as? String ?? "")),
            vectors["seed_hex"] as? String
        )
        XCTAssertEqual(try Bip39.entropyToMnemonic(Hex.decode(vectors["entropy_hex"] as! String)), mnemonic)
    }

    func testMainnetDerivationAndSignedTransaction() throws {
        try assertNetwork("mainnet", .mainnet)
    }

    func testTestnetDerivationAndSignedTransaction() throws {
        try assertNetwork("testnet", .testnet)
    }

    func testAmountParsingIsExact() throws {
        XCTAssertEqual(try Amount.parseDoge("1"), 100_000_000)
        XCTAssertEqual(try Amount.parseDoge("0.00000001"), 1)
        XCTAssertEqual(try Amount.parseDoge("0.01"), 1_000_000)
        XCTAssertEqual(Amount.formatDoge(150_000_000), "1.5")
        XCTAssertEqual(Amount.formatDoge(1), "0.00000001")
    }

    func testAddressValidationRejectsWrongNetwork() throws {
        let main = try XCTUnwrap((vectors["mainnet"] as? [String: Any])?["address"] as? String)
        let test = try XCTUnwrap((vectors["testnet"] as? [String: Any])?["address"] as? String)
        XCTAssertTrue(DogecoinAddress.isValid(main, network: .mainnet))
        XCTAssertTrue(DogecoinAddress.isValid(test, network: .testnet))
        XCTAssertFalse(DogecoinAddress.isValid(main, network: .testnet))
        XCTAssertFalse(DogecoinAddress.isValid(test, network: .mainnet))
    }

    func testSendParserAcceptsBareAddressAndBip21URI() throws {
        let main = try XCTUnwrap((vectors["mainnet"] as? [String: Any])?["address"] as? String)
        let bare = try DogecoinAddress.parsePaymentURI(main, network: .mainnet)
        XCTAssertEqual(bare.address, main)
        XCTAssertNil(bare.amountKoinu)

        let uri = try DogecoinAddress.parsePaymentURI("dogecoin:\(main)?amount=1.25", network: .mainnet)
        XCTAssertEqual(uri.address, main)
        XCTAssertEqual(uri.amountKoinu, 125_000_000)
    }

    func testSendParserAcceptsCoreAndWalletQRFormats() throws {
        let main = try XCTUnwrap((vectors["mainnet"] as? [String: Any])?["address"] as? String)
        let slashes = try DogecoinAddress.parsePaymentURI("dogecoin://\(main)", network: .mainnet)
        XCTAssertEqual(slashes.address, main)
        XCTAssertNil(slashes.amountKoinu)

        let core = try DogecoinAddress.parsePaymentURI(
            "  dogecoin:\(main)?amount=1000.00&label=TipJar&message=Thanks%20from%20Core\n",
            network: .mainnet
        )
        XCTAssertEqual(core.address, main)
        XCTAssertEqual(core.amountKoinu, 100_000_000_000)

        let legacy = try DogecoinAddress.parsePaymentURI("doge://\(main)?amount=1.5&label=Jar", network: .mainnet)
        XCTAssertEqual(legacy.address, main)
        XCTAssertEqual(legacy.amountKoinu, 150_000_000)
    }

    func testP2SHAddressesDecodeAndBuildOutputScripts() throws {
        let hash = try Hex.decode("b3c525e11ae170eed4d54b62130f920c0cf66585")
        let main = try DogecoinAddress.decode("A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD", expected: .mainnet)
        XCTAssertEqual(main.type, .p2sh)
        XCTAssertEqual(main.hash160, hash)
        XCTAssertEqual(Hex.encode(try DogecoinAddress.outputScript(main)), "a914b3c525e11ae170eed4d54b62130f920c0cf6658587")
        XCTAssertTrue(DogecoinAddress.isValid("A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD", network: .mainnet))
        XCTAssertFalse(DogecoinAddress.isValid("A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD", network: .testnet))

        let test = try DogecoinAddress.decode("2N9dm7hhD35kNdYgMLG66D3L4WJSBTJ8NKG", expected: .testnet)
        XCTAssertEqual(test.type, .p2sh)
        XCTAssertEqual(test.hash160, hash)
        let parsed = try DogecoinAddress.parsePaymentURI("dogecoin://A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD?amount=2", network: .mainnet)
        XCTAssertEqual(parsed.address, "A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD")
        XCTAssertEqual(parsed.amountKoinu, 200_000_000)
    }

    func testSpendServicePaysP2SHRecipient() throws {
        let mnemonic = try XCTUnwrap(vectors["mnemonic"] as? String)
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        let recipient = "A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD"
        let utxo = UTXO(txid: String(repeating: "11", count: 32), vout: 0, valueKoinu: 5_000_000_000)
        let preview = try SpendService.preview(
            account: account,
            utxos: [utxo],
            recipient: recipient,
            amountKoinu: 1_000_000_000,
            sendMax: false
        )
        let signed = try SpendService.sign(account: account, preview: preview)
        let decoded = try DogecoinAddress.decode(recipient, expected: .mainnet)
        XCTAssertTrue(signed.rawHex.contains(Hex.encode(try DogecoinAddress.outputScript(decoded))))
    }

    func testCoinSelectionDiscardsDustChange() throws {
        let feeNoChange = try Amount.estimateFee(inputCount: 1, outputCount: 1)
        let amount: Int64 = 1_000_000_000
        let value = amount + feeNoChange + 500_000
        let plan = try CoinSelection.plan(
            utxos: [UTXO(txid: String(repeating: "cc", count: 32), vout: 0, valueKoinu: value)],
            amountKoinu: amount,
            sendMax: false
        )
        XCTAssertEqual(plan.changeKoinu, 0)
        XCTAssertEqual(plan.feeKoinu, value - amount)
    }

    private func assertNetwork(_ name: String, _ network: DogecoinNetwork) throws {
        let node = try XCTUnwrap(vectors[name] as? [String: Any])
        let mnemonic = try XCTUnwrap(vectors["mnemonic"] as? String)
        let account = try WalletFactory.account(from: mnemonic, network: network)
        XCTAssertEqual(account.derivationPath, node["derivation_path"] as? String)
        XCTAssertEqual(Hex.encode(account.privateKey), node["private_key_hex"] as? String)
        XCTAssertEqual(Hex.encode(account.publicKeyCompressed), node["public_key_compressed_hex"] as? String)
        XCTAssertEqual(account.wif, node["wif"] as? String)
        XCTAssertEqual(account.address, node["address"] as? String)

        let tx = try XCTUnwrap(node["signed_transaction"] as? [String: Any])
        let senderScript = try DogecoinAddress.p2pkhScript(hash160: try Hex.decode(node["hash160_hex"] as! String))
        let recipient = try DogecoinAddress.decode(tx["recipient_address"] as! String, expected: network)
        let recipientScript = try DogecoinAddress.p2pkhScript(hash160: recipient.hash160)
        let inputs = [
            UnsignedInput(
                txid: tx["prev_txid"] as! String,
                vout: Int(int64(tx["prev_vout"])),
                valueKoinu: int64(tx["prev_value_koinu"]),
                scriptPubKey: senderScript
            )
        ]
        let outputs = [
            TxOutput(valueKoinu: int64(tx["amount_koinu"]), scriptPubKey: recipientScript),
            TxOutput(valueKoinu: int64(tx["change_koinu"]), scriptPubKey: senderScript),
        ]
        let sighash = try DogecoinTransaction.signatureHash(inputs: inputs, outputs: outputs, inputIndex: 0)
        XCTAssertEqual(Hex.encode(sighash), tx["sighash_hex"] as? String)
        let der = try Secp256k1.signDigest(privateKey: account.privateKey, digest: sighash)
        XCTAssertEqual(Hex.encode(der), tx["signature_der_hex"] as? String)
        XCTAssertTrue(Secp256k1.verifyDigest(publicKeyCompressed: account.publicKeyCompressed, digest: sighash, derSignature: der))

        let signed = try DogecoinTransaction.buildAndSign(
            inputs: inputs,
            outputs: outputs,
            privateKey: account.privateKey,
            publicKeyCompressed: account.publicKeyCompressed
        )
        XCTAssertEqual(signed.rawHex, tx["raw_hex"] as? String)
        XCTAssertEqual(signed.txid, tx["txid"] as? String)
        XCTAssertEqual(signed.sizeBytes, Int(int64(tx["size_bytes"])))
    }

    private func vectorsURL() throws -> URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let candidate = url.appendingPathComponent("spec/test-vectors.json")
        if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        throw XCTSkip("spec/test-vectors.json not found from \(#filePath)")
    }

    private func int64(_ value: Any?) -> Int64 {
        if let n = value as? Int64 { return n }
        if let n = value as? Int { return Int64(n) }
        if let n = value as? NSNumber { return n.int64Value }
        return 0
    }
}
