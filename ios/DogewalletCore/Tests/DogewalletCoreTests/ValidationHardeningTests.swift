import XCTest
@testable import DogewalletCore

final class ValidationHardeningTests: XCTestCase {
    private let mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
    private let txid = String(repeating: "11", count: 32)
    private let script = Data(repeating: 0x51, count: 25)

    func testMaxMoneyExceededRejected() throws {
        XCTAssertThrowsError(try Amount.parseDoge("10000000000.00000001"))
        XCTAssertThrowsError(try Amount.requireMoneyRange(Amount.maxMoneyKoinu + 1))
        XCTAssertThrowsError(
            try CoinSelection.plan(
                utxos: [UTXO(txid: txid, vout: 0, valueKoinu: Amount.maxMoneyKoinu + 1)],
                amountKoinu: 1_000_000_000,
                sendMax: false
            )
        )
        XCTAssertEqual(try Amount.parseDoge("10000000000"), Amount.maxMoneyKoinu)
    }

    func testNegativeVoutRejectedWithoutCrashing() throws {
        XCTAssertThrowsError(try Outpoint.validate(txid: txid, vout: -1))
        XCTAssertThrowsError(
            try CoinSelection.plan(
                utxos: [UTXO(txid: txid, vout: -1, valueKoinu: 2_000_000_000)],
                amountKoinu: 1_000_000_000,
                sendMax: false
            )
        )
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        let changeScript = try DogecoinAddress.p2pkhScript(hash160: Hashes.hash160(account.publicKeyCompressed))
        XCTAssertThrowsError(
            try DogecoinTransaction.buildAndSign(
                inputs: [UnsignedInput(txid: txid, vout: -1, valueKoinu: 2_000_000_000, scriptPubKey: changeScript)],
                outputs: [TxOutput(valueKoinu: 1_000_000_000, scriptPubKey: changeScript)],
                privateKey: account.privateKey,
                publicKeyCompressed: account.publicKeyCompressed
            )
        )
    }

    func testNon32ByteTxidRejected() {
        XCTAssertThrowsError(try Outpoint.validate(txid: String(repeating: "11", count: 31), vout: 0))
        XCTAssertThrowsError(try Outpoint.validate(txid: String(repeating: "zz", count: 32), vout: 0))
        XCTAssertThrowsError(
            try CoinSelection.plan(
                utxos: [UTXO(txid: "abcd", vout: 0, valueKoinu: 2_000_000_000)],
                amountKoinu: 1_000_000_000,
                sendMax: false
            )
        )
    }

    func testOverflowInAmountParsingAndUtxoSumRejected() {
        XCTAssertThrowsError(try Amount.parseDoge("92233720369"))
        XCTAssertThrowsError(try Amount.add(Int64.max, 1))
        XCTAssertThrowsError(
            try CoinSelection.plan(
                utxos: [
                    UTXO(txid: String(repeating: "11", count: 32), vout: 0, valueKoinu: 600_000_000_000_000_000),
                    UTXO(txid: String(repeating: "22", count: 32), vout: 1, valueKoinu: 600_000_000_000_000_000),
                ],
                amountKoinu: nil,
                sendMax: true
            )
        )
    }

    func testStrictJSONRejectsFloatAndBoolForKoinuAndVout() async throws {
        let floatVout = """
        [{"txid":"\(txid)","vout":1.9,"value":100000000}]
        """
        let boolValue = """
        [{"txid":"\(txid)","vout":0,"value":true}]
        """
        let floatValue = """
        [{"txid":"\(txid)","vout":0,"value":1.9}]
        """
        await assertUTXORejected(floatVout)
        await assertUTXORejected(boolValue)
        await assertUTXORejected(floatValue)

        let client = EsploraClient(
            baseURL: "https://example.com",
            transport: StubTransport(payload: Data("[{\"txid\":\"\(txid)\",\"vout\":0,\"value\":100000000,\"status\":{\"confirmed\":true}}]".utf8))
        )
        let utxos = try await client.getUTXOs(address: "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC")
        XCTAssertEqual(utxos.count, 1)
        XCTAssertEqual(utxos[0].valueKoinu, 100_000_000)
    }

    func testVerifyDigestRejectsNon32ByteDigestAndHighS() throws {
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        let digest = Data(repeating: 0x11, count: 32)
        let der = try Secp256k1.signDigest(privateKey: account.privateKey, digest: digest)
        XCTAssertTrue(Secp256k1.verifyDigest(publicKeyCompressed: account.publicKeyCompressed, digest: digest, derSignature: der))
        XCTAssertFalse(
            Secp256k1.verifyDigest(
                publicKeyCompressed: account.publicKeyCompressed,
                digest: Data(repeating: 0x11, count: 31),
                derSignature: der
            )
        )
        let highS = try highSSignature(from: der)
        XCTAssertFalse(
            Secp256k1.verifyDigest(
                publicKeyCompressed: account.publicKeyCompressed,
                digest: digest,
                derSignature: highS
            )
        )
    }

    func testInvalidAPIURLDoesNotForceUnwrap() async {
        let client = EsploraClient(baseURL: "http://[invalid", transport: StubTransport(payload: Data("[]".utf8)))
        do {
            _ = try await client.getUTXOs(address: "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC")
            XCTFail("invalid URL should throw")
        } catch {
            XCTAssertTrue(true)
        }
    }

    private func assertUTXORejected(_ json: String) async {
        let client = EsploraClient(baseURL: "https://example.com", transport: StubTransport(payload: Data(json.utf8)))
        do {
            _ = try await client.getUTXOs(address: "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC")
            XCTFail("expected strict JSON rejection")
        } catch {
            XCTAssertTrue(true)
        }
    }

    private func highSSignature(from der: Data) throws -> Data {
        let bytes = [UInt8](der)
        guard bytes.count > 8, bytes[0] == 0x30 else { throw WalletError.signingFailed }
        var offset = 2
        guard bytes[offset] == 0x02 else { throw WalletError.signingFailed }
        let rLen = Int(bytes[offset + 1])
        let r = Array(bytes[(offset + 2)..<(offset + 2 + rLen)])
        offset = offset + 2 + rLen
        guard bytes[offset] == 0x02 else { throw WalletError.signingFailed }
        let sLen = Int(bytes[offset + 1])
        var s = Array(bytes[(offset + 2)..<(offset + 2 + sLen)])
        if s.first == 0x00 { s.removeFirst() }
        let n: [UInt8] = [
            0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
            0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe,
            0xba, 0xae, 0xdc, 0xe6, 0xaf, 0x48, 0xa0, 0x3b,
            0xbf, 0xd2, 0x5e, 0x8c, 0xd0, 0x36, 0x41, 0x41,
        ]
        let sPadded = [UInt8](repeating: 0, count: 32 - s.count) + s
        var high = [UInt8](repeating: 0, count: 32)
        var borrow = 0
        for i in stride(from: 31, through: 0, by: -1) {
            let diff = Int(n[i]) - Int(sPadded[i]) - borrow
            if diff < 0 {
                high[i] = UInt8(diff + 256)
                borrow = 1
            } else {
                high[i] = UInt8(diff)
                borrow = 0
            }
        }
        while high.first == 0x00 && high.count > 1 { high.removeFirst() }
        if high[0] & 0x80 != 0 { high.insert(0x00, at: 0) }
        let rEnc = r
        var body = Data([0x02, UInt8(rEnc.count)])
        body.append(contentsOf: rEnc)
        body.append(contentsOf: [0x02, UInt8(high.count)])
        body.append(contentsOf: high)
        var out = Data([0x30, UInt8(body.count)])
        out.append(body)
        return out
    }
}

private struct StubTransport: HTTPTransport {
    var payload: Data
    func get(url: URL) async throws -> Data { payload }
    func post(url: URL, body: Data, contentType: String) async throws -> Data { payload }
}
