import XCTest
@testable import DogewalletCore

final class SoChainClientTests: XCTestCase {
    private let address = "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"
    private let txid = String(repeating: "aa", count: 32)
    private let otherTxid = String(repeating: "bb", count: 32)
    private let rawHex =
        "01000000011111111111111111111111111111111111111111111111111111111111111111000000006b483045022100a0904019a8441bb05a94f695bc1a07b277d2ca1d40a5ee9094b8639c084693ae0220653c6466e39265699fed484c17ed1fdbd10455e121381ac7e92b07db30e8e557012102cc6b0dc33aabcf3a23643e5e2919a80c50fb3dd2129ce409bbc5f0d4643d05e0ffffffff0200ca9a3b000000001976a9143bf96544e911ca728f5fabf5a4f3b65deab684c488ac30b567ee000000001976a9144a483568665dcdfa68dd58a1f62893448a64333988ac00000000"
    private let signedTxid = "cacd8bcc8018d7e80ef9e215dfdded93d98b0652d3c8e5775230475fc3166e32"
    private let prevHex = "0100000001" + String(repeating: "11", count: 40)

    func testParseSignedDogeConvertsDecimalStringsToExactKoinu() throws {
        XCTAssertEqual(try Amount.parseSignedDoge("62235.40467666"), 6_223_540_467_666)
        XCTAssertEqual(try Amount.parseSignedDoge("0.00000000"), 0)
        XCTAssertEqual(try Amount.parseSignedDoge("0.02000000"), 2_000_000)
        XCTAssertEqual(try Amount.parseSignedDoge("-1.50000000"), -150_000_000)
        XCTAssertEqual(try Amount.parseSignedDoge("-0.00000001"), -1)
    }

    func testBalanceParsesNegativeUnconfirmedWithoutFloatingPoint() async throws {
        let client = SoChainClient(
            baseURL: ApiBackend.sochainBaseURL,
            network: .mainnet,
            transport: RoutingTransport(gets: [
                "/balance/DOGE/\(address)": Data("""
                {"status":"success","data":{"confirmed":"62235.40467666","unconfirmed":"-1.50000000"}}
                """.utf8),
            ])
        )
        let balance = try await client.getBalance(address: address)
        XCTAssertEqual(balance.confirmedKoinu, 6_223_540_467_666)
        XCTAssertEqual(balance.unconfirmedKoinu, -150_000_000)
        XCTAssertEqual(balance.totalKoinu, 6_223_390_467_666)
    }

    func testAddressSummaryUsesBalanceAndTransactions() async throws {
        let transport = RoutingTransport(gets: [
            "/balance/DOGE/\(address)": Data("""
            {"status":"success","data":{"confirmed":"1.00000000","unconfirmed":"0.02000000"}}
            """.utf8),
            "/transactions/DOGE/\(address)/1": Data("""
            {"status":"success","data":{"transactions":[
              {"hash":"\(txid)","value_sent":"0.00000000","value_received":"0.02000000","balance_change":"0.02000000","time":1797355562,"block":6499793},
              {"hash":"\(otherTxid)","value_sent":"1.50000000","value_received":"0.00000000","balance_change":"-1.50000000","time":1797355500,"block":null}
            ]}}
            """.utf8),
        ])
        let client = SoChainClient(baseURL: ApiBackend.sochainBaseURL, network: .mainnet, transport: transport)
        let summary = try await client.getAddressSummary(address: address)
        XCTAssertEqual(summary.balance.confirmedKoinu, 100_000_000)
        XCTAssertEqual(summary.balance.unconfirmedKoinu, 2_000_000)
        XCTAssertEqual(summary.history.count, 2)
        XCTAssertEqual(summary.history[0].txid, txid)
        XCTAssertEqual(summary.history[0].amountKoinu, 2_000_000)
        XCTAssertEqual(summary.history[0].confirmations, 1)
        XCTAssertEqual(summary.history[0].timestampEpochSeconds, 1_797_355_562)
        XCTAssertTrue(summary.history[0].incoming)
        XCTAssertEqual(summary.history[1].amountKoinu, -150_000_000)
        XCTAssertEqual(summary.history[1].confirmations, 0)
        XCTAssertFalse(summary.history[1].incoming)
        XCTAssertEqual(transport.requestedGets.count, 2)
    }

    func testUnspentOutputsCacheInlineTxHexAndSkipUnconfirmed() async throws {
        let transport = RoutingTransport(gets: [
            "/unspent_outputs/DOGE/\(address)/1": Data("""
            {"status":"success","data":{"outputs":[
              {"hash":"\(txid)","index":0,"script":"76a91400","address":"\(address)","value":"1.00000000","block":2605714,"tx_hex":"\(prevHex)"},
              {"hash":"\(otherTxid)","index":1,"script":"76a91400","address":"\(address)","value":"0.50000000","block":null,"tx_hex":"00"}
            ]}}
            """.utf8),
            "/unspent_outputs/DOGE/\(address)/2": Data("""
            {"status":"success","data":{"outputs":[]}}
            """.utf8),
        ])
        let client = SoChainClient(baseURL: ApiBackend.sochainBaseURL, network: .mainnet, transport: transport)
        let utxos = try await client.getUTXOs(address: address)
        XCTAssertEqual(utxos.count, 1)
        XCTAssertEqual(utxos[0].txid, txid)
        XCTAssertEqual(utxos[0].valueKoinu, 100_000_000)
        let hex = try await client.getRawTransactionHex(txid: txid)
        XCTAssertEqual(hex, prevHex)
        XCTAssertFalse(transport.requestedGets.contains { $0.contains("/transaction/") })
        XCTAssertFalse(transport.requestedGets.contains { $0.contains("includeHex=true") })
    }

    func testRawTransactionHexFallsBackToSoChainThenBlockCypher() async throws {
        let transport = RoutingTransport(gets: [
            "/transaction/DOGE/\(txid)": Data("""
            {"status":"success","data":{"tx_hex":"\(prevHex)"}}
            """.utf8),
            "/txs/\(otherTxid)?includeHex=true": Data("""
            {"hex":"aabbcc"}
            """.utf8),
        ])
        let client = SoChainClient(baseURL: ApiBackend.sochainBaseURL, network: .mainnet, transport: transport)
        let first = try await client.getRawTransactionHex(txid: txid)
        XCTAssertEqual(first, prevHex)
        let second = try await client.getRawTransactionHex(txid: otherTxid)
        XCTAssertEqual(second, "aabbcc")
        XCTAssertTrue(transport.requestedGets.contains { $0.contains("/transaction/DOGE/\(txid)") })
        XCTAssertTrue(transport.requestedGets.contains { $0.contains("/txs/\(otherTxid)?includeHex=true") })
    }

    func testBroadcastUsesBlockCypherAndFallsBackToBlockchairOnMainnet429() async throws {
        let success = RoutingTransport(
            posts: [PostResult(body: Data("""
            {"tx":{"hash":"\(signedTxid)"}}
            """.utf8))]
        )
        let client = SoChainClient(baseURL: ApiBackend.sochainBaseURL, network: .mainnet, transport: success)
        let txid = try await client.broadcast(rawTxHex: rawHex)
        XCTAssertEqual(txid, signedTxid)
        XCTAssertTrue(success.requestedPosts[0].contains("api.blockcypher.com/v1/doge/main/txs/push"))

        let fallback = RoutingTransport(
            posts: [
                PostResult(error: WalletError.network(HTTPErrorBody.message(code: 429, body: #"{"error":"Limits exceeded"}"#))),
                PostResult(body: Data("""
                {"data":{"transaction_hash":"\(signedTxid)"}}
                """.utf8)),
            ]
        )
        let fallbackClient = SoChainClient(baseURL: ApiBackend.sochainBaseURL, network: .mainnet, transport: fallback)
        let fallbackTxid = try await fallbackClient.broadcast(rawTxHex: rawHex)
        XCTAssertEqual(fallbackTxid, signedTxid)
        XCTAssertEqual(fallback.requestedPosts.count, 2)
        XCTAssertTrue(fallback.requestedPosts[1].contains("api.blockchair.com/dogecoin/push/transaction"))
    }

    func testBroadcastTreatsDuplicateAsSuccessAndSkipsBlockchairOnTestnet() async throws {
        let duplicate = RoutingTransport(
            posts: [
                PostResult(
                    error: WalletError.network(
                        HTTPErrorBody.message(
                            code: 400,
                            body: #"{"error":"Error validating transaction: Transaction with hash \#(signedTxid) already exists."}"#
                        )
                    )
                ),
            ]
        )
        let client = SoChainClient(baseURL: ApiBackend.sochainBaseURL, network: .mainnet, transport: duplicate)
        let accepted = try await client.broadcast(rawTxHex: rawHex)
        XCTAssertEqual(accepted, signedTxid)

        let testnet = RoutingTransport(
            posts: [
                PostResult(error: WalletError.network(HTTPErrorBody.message(code: 429, body: #"{"error":"Limits exceeded"}"#))),
            ]
        )
        let testnetClient = SoChainClient(baseURL: ApiBackend.sochainBaseURL, network: .testnet, transport: testnet)
        do {
            _ = try await testnetClient.broadcast(rawTxHex: rawHex)
            XCTFail("testnet 429 should not fall back to Blockchair")
        } catch {
            XCTAssertTrue(error.localizedDescription.hasPrefix("HTTP 429"))
        }
        XCTAssertEqual(testnet.requestedPosts.count, 1)
        XCTAssertTrue(testnet.requestedPosts[0].contains("/doge/test3/txs/push"))
    }

    func testFactoryRoutesSoChainBlockCypherAndEsplora() throws {
        XCTAssertTrue(try NetworkClientFactory.create(baseURL: ApiBackend.sochainBaseURL, network: .testnet) is SoChainClient)
        XCTAssertTrue(try NetworkClientFactory.create(baseURL: "https://api.blockcypher.com/v1/doge/main?token=abc") is BlockCypherClient)
        XCTAssertTrue(try NetworkClientFactory.create(baseURL: "https://doge-electrs-testnet-demo.qed.me") is EsploraClient)
    }

    func testLegacyBlockCypherDefaultUrlsMigrateToSoChain() {
        XCTAssertEqual(ApiBackend.resolveStoredURL(nil, network: .mainnet), ApiBackend.sochainBaseURL)
        XCTAssertEqual(ApiBackend.resolveStoredURL("  ", network: .testnet), ApiBackend.sochainBaseURL)
        XCTAssertEqual(
            ApiBackend.resolveStoredURL(ApiBackend.legacyBlockCypherMainnet, network: .mainnet),
            ApiBackend.sochainBaseURL
        )
        XCTAssertEqual(
            ApiBackend.resolveStoredURL("\(ApiBackend.legacyBlockCypherTestnet)/", network: .testnet),
            ApiBackend.sochainBaseURL
        )
        XCTAssertEqual(
            ApiBackend.resolveStoredURL("https://api.blockcypher.com/v1/doge/main?token=abc", network: .mainnet),
            "https://api.blockcypher.com/v1/doge/main?token=abc"
        )
        XCTAssertEqual(
            ApiBackend.resolveStoredURL("https://example.com/esplora", network: .mainnet),
            "https://example.com/esplora"
        )
        XCTAssertEqual(DogecoinNetwork.mainnet.defaultAPIBaseURL, "https://sochain.com/api/v3")
        XCTAssertEqual(DogecoinNetwork.testnet.defaultAPIBaseURL, "https://sochain.com/api/v3")
    }
}

private struct PostResult {
    var body: Data = Data()
    var error: Error? = nil
}

private final class RoutingTransport: HTTPTransport, @unchecked Sendable {
    let gets: [String: Data]
    var posts: [PostResult]
    var requestedGets: [String] = []
    var requestedPosts: [String] = []
    private let lock = NSLock()

    init(gets: [String: Data] = [:], posts: [PostResult] = []) {
        self.gets = gets
        self.posts = posts
    }

    func get(url: URL) async throws -> Data {
        lock.lock()
        requestedGets.append(url.absoluteString)
        lock.unlock()
        let match = gets.keys.sorted { $0.count > $1.count }.first { url.absoluteString.contains($0) }
        guard let match, let data = gets[match] else {
            throw WalletError.network("Unexpected URL \(url.absoluteString)")
        }
        return data
    }

    func post(url: URL, body: Data, contentType: String) async throws -> Data {
        lock.lock()
        requestedPosts.append(url.absoluteString)
        guard !posts.isEmpty else {
            lock.unlock()
            throw WalletError.network("Unexpected POST \(url.absoluteString)")
        }
        let next = posts.removeFirst()
        lock.unlock()
        if let error = next.error { throw error }
        return next.body
    }
}
