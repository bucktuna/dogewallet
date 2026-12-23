import XCTest
@testable import DogewalletCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class Round2AuditTests: XCTestCase {
    private let mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
    private let address = "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"

    func testWalletBalanceTotalDoesNotTrapOnOverflow() {
        let overflow = WalletBalance(confirmedKoinu: Int64.max, unconfirmedKoinu: 1)
        XCTAssertEqual(overflow.totalKoinu, Int64.max)
        let normal = WalletBalance(confirmedKoinu: 100, unconfirmedKoinu: 50)
        XCTAssertEqual(normal.totalKoinu, 150)
        let negative = WalletBalance(confirmedKoinu: 100, unconfirmedKoinu: -40)
        XCTAssertEqual(negative.totalKoinu, 60)
    }

    func testSpendServiceRejectsPreviewFeeMismatch() throws {
        let account = try WalletFactory.account(from: mnemonic, network: .mainnet)
        let preview = try SpendService.preview(
            account: account,
            utxos: [UTXO(txid: String(repeating: "11", count: 32), vout: 0, valueKoinu: 5_000_000_000)],
            recipient: account.address,
            amountKoinu: 1_000_000_000,
            sendMax: false
        )
        let signed = try SpendService.sign(account: account, preview: preview)
        XCTAssertEqual(signed.feeKoinu, preview.feeKoinu)

        let mismatched = SendPreview(
            recipient: preview.recipient,
            amountKoinu: preview.amountKoinu,
            feeKoinu: preview.feeKoinu + 1,
            changeKoinu: preview.changeKoinu,
            sendMax: preview.sendMax,
            plan: preview.plan,
            highFeeWarning: preview.highFeeWarning
        )
        XCTAssertThrowsError(try SpendService.sign(account: account, preview: mismatched)) { error in
            XCTAssertEqual(error as? WalletError, .previewFeeMismatch)
        }
    }

    func testRedirectDelegateRefusesHTTPRedirects() {
        let delegate = RedirectBlockingSessionDelegate()
        let session = URLSession(configuration: .ephemeral)
        let task = session.dataTask(with: URL(string: "https://example.com")!)
        let response = HTTPURLResponse(
            url: URL(string: "https://example.com")!,
            statusCode: 302,
            httpVersion: "HTTP/1.1",
            headerFields: ["Location": "https://evil.example/steal"]
        )!
        let request = URLRequest(url: URL(string: "https://evil.example/steal")!)
        let redirected = expectation(description: "redirect refused")
        delegate.urlSession(
            session,
            task: task,
            willPerformHTTPRedirection: response,
            newRequest: request
        ) { next in
            XCTAssertNil(next)
            redirected.fulfill()
        }
        wait(for: [redirected], timeout: 1)
        task.cancel()
    }

    func testRawTransactionFetchRejectsInvalidTxid() async {
        let esplora = EsploraClient(
            baseURL: "https://example.com",
            transport: RecordingTransport()
        )
        do {
            _ = try await esplora.getRawTransactionHex(txid: "../etc/passwd")
            XCTFail("invalid txid should be rejected")
        } catch {
            XCTAssertEqual(error as? WalletError, .invalidOutpoint)
        }

        let blockcypher = BlockCypherClient(
            baseURL: "https://api.blockcypher.com/v1/doge/main",
            transport: RecordingTransport()
        )
        do {
            _ = try await blockcypher.getRawTransactionHex(txid: "abcd")
            XCTFail("invalid txid should be rejected")
        } catch {
            XCTAssertEqual(error as? WalletError, .invalidOutpoint)
        }
    }

    func testHash160LengthIsRequiredForOutputScripts() throws {
        XCTAssertThrowsError(try DogecoinAddress.p2pkhScript(hash160: Data(repeating: 0x11, count: 19)))
        XCTAssertThrowsError(try DogecoinAddress.p2shScript(hash160: Data(repeating: 0x11, count: 21)))
        XCTAssertEqual(try DogecoinAddress.p2pkhScript(hash160: Data(repeating: 0x11, count: 20)).count, 25)
        XCTAssertEqual(try DogecoinAddress.p2shScript(hash160: Data(repeating: 0x11, count: 20)).count, 23)
    }

    func testBip32RejectsUnhardenedIndexAtHardenedBit() throws {
        let seed = try Bip39.mnemonicToSeed(mnemonic)
        XCTAssertThrowsError(try Bip32.derivePath(seed: seed, path: "m/2147483648")) { error in
            XCTAssertEqual(error as? WalletError, .invalidDerivationIndex)
        }
        XCTAssertNoThrow(try Bip32.derivePath(seed: seed, path: "m/44'/3'/0'/0/0"))
    }

    func testTransactionParserRejectsSegWitMarkerAndOversizedScripts() {
        let segwit = "01000000000100"
        XCTAssertThrowsError(try TransactionParser.parse(rawHex: segwit))

        let oversized = "0100000001" + String(repeating: "11", count: 32) + "00000000" + "fd1127"
        XCTAssertThrowsError(try TransactionParser.parse(rawHex: oversized))
        XCTAssertEqual(TransactionParser.maxScriptSize, 10_000)
    }

    func testHistoryItemIDIsLowercasedTxid() {
        let item = HistoryItem(
            txid: String(repeating: "AB", count: 32),
            amountKoinu: 1,
            confirmations: 1,
            timestampEpochSeconds: nil,
            incoming: true
        )
        XCTAssertEqual(item.id, String(repeating: "ab", count: 32))
    }
}

private final class RecordingTransport: HTTPTransport, @unchecked Sendable {
    func get(url: URL) async throws -> Data {
        XCTFail("transport should not be called for an invalid txid: \(url)")
        return Data()
    }

    func post(url: URL, body: Data, contentType: String) async throws -> Data {
        XCTFail("transport should not be called for an invalid txid: \(url)")
        return Data()
    }
}
