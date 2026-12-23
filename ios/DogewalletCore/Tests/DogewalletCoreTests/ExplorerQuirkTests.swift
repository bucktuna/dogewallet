import XCTest
@testable import DogewalletCore

final class ExplorerQuirkTests: XCTestCase {
    private let address = "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"
    private let confirmedTxid = String(repeating: "aa", count: 32)
    private let mempoolTxid = String(repeating: "bb", count: 32)
    private let sharedTxid = String(repeating: "cc", count: 32)

    func testEsploraHistoryDedupesMempoolAndConfirmedByTxid() async throws {
        let mempool = """
        [\(esploraTx(txid: mempoolTxid, confirmed: false, value: 100_000_000)),
         \(esploraTx(txid: sharedTxid.uppercased(), confirmed: false, value: 200_000_000))]
        """
        let confirmed = """
        [\(esploraTx(txid: sharedTxid, confirmed: true, value: 200_000_000)),
         \(esploraTx(txid: confirmedTxid, confirmed: true, value: 300_000_000)),
         \(esploraTx(txid: confirmedTxid.uppercased(), confirmed: true, value: 300_000_000))]
        """
        let client = EsploraClient(
            baseURL: "https://example.com",
            transport: RoutingTransport(routes: [
                "/txs/mempool": Data(mempool.utf8),
                "/txs": Data(confirmed.utf8),
            ])
        )
        let history = try await client.getHistory(address: address)
        XCTAssertEqual(history.map(\.txid).map { $0.lowercased() }, [mempoolTxid, sharedTxid, confirmedTxid])
        XCTAssertEqual(history[0].confirmations, 0)
        XCTAssertEqual(history[1].confirmations, 1)
        XCTAssertEqual(history[2].confirmations, 1)
    }

    func testEsploraUtxoParsingFiltersUnconfirmed() async throws {
        let json = """
        [
          {"txid":"\(confirmedTxid)","vout":0,"value":100000000,"status":{"confirmed":true}},
          {"txid":"\(mempoolTxid)","vout":1,"value":200000000,"status":{"confirmed":false}},
          {"txid":"\(sharedTxid)","vout":0,"value":300000000}
        ]
        """
        let client = EsploraClient(
            baseURL: "https://example.com",
            transport: RoutingTransport(routes: ["/utxo": Data(json.utf8)])
        )
        let utxos = try await client.getUTXOs(address: address)
        XCTAssertEqual(utxos.count, 1)
        XCTAssertEqual(utxos[0].txid, confirmedTxid)
        XCTAssertEqual(utxos[0].valueKoinu, 100_000_000)
    }

    func testBlockCypherParsesUnconfirmedTxrefsAndPaginates() async throws {
        let page1 = """
        {
          "hasMore": true,
          "unconfirmed_txrefs": [
            {"tx_hash":"\(mempoolTxid)","value":100000000,"confirmations":0}
          ],
          "txrefs": [
            {"tx_hash":"\(confirmedTxid)","value":200000000,"confirmations":3,"block_height":120,"tx_output_n":0,"spent":false},
            {"tx_hash":"\(sharedTxid)","value":300000000,"confirmations":2,"block_height":110,"tx_output_n":1,"spent":false}
          ]
        }
        """
        let page2 = """
        {
          "hasMore": true,
          "txrefs": [
            {"tx_hash":"\(confirmedTxid.uppercased())","value":200000000,"confirmations":4,"block_height":90,"tx_output_n":0,"spent":false},
            {"tx_hash":"\(String(repeating: "dd", count: 32))","value":400000000,"confirmations":5,"block_height":80,"tx_output_n":0,"spent":false}
          ]
        }
        """
        let stalled = """
        {
          "hasMore": true,
          "txrefs": [
            {"tx_hash":"\(String(repeating: "dd", count: 32))","value":400000000,"confirmations":5,"block_height":80,"tx_output_n":0,"spent":false}
          ]
        }
        """
        let transport = RoutingTransport(routes: [
            "before=111": Data(page2.utf8),
            "before=81": Data(stalled.utf8),
            "/addrs/": Data(page1.utf8),
        ])
        let client = BlockCypherClient(baseURL: "https://api.blockcypher.com/v1/doge/main", transport: transport)

        let history = try await client.getHistory(address: address)
        XCTAssertEqual(history.map { $0.txid.lowercased() }, [
            mempoolTxid,
            confirmedTxid,
            sharedTxid,
            String(repeating: "dd", count: 32),
        ])
        XCTAssertEqual(history[0].confirmations, 0)
        XCTAssertTrue(transport.requested.contains { $0.contains("before=111") })
        XCTAssertTrue(transport.requested.contains { $0.contains("before=81") })

        transport.requested.removeAll()
        let utxos = try await client.getUTXOs(address: address)
        XCTAssertEqual(Set(utxos.map { $0.txid.lowercased() }), [
            confirmedTxid,
            sharedTxid,
            String(repeating: "dd", count: 32),
        ])
        XCTAssertEqual(utxos.count, 3)
        XCTAssertFalse(utxos.contains { $0.txid.lowercased() == mempoolTxid })
    }

    func testEsploraHistoryAcceptsNullBlockTime() async throws {
        let json = """
        [{"txid":"\(confirmedTxid)","vin":[],"vout":[{"scriptpubkey_address":"\(address)","value":100000000}],"status":{"confirmed":false,"block_time":null}}]
        """
        let client = EsploraClient(
            baseURL: "https://example.com",
            transport: RoutingTransport(routes: [
                "/txs/mempool": Data("[]".utf8),
                "/txs": Data(json.utf8),
            ])
        )
        let history = try await client.getHistory(address: address)
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history[0].txid, confirmedTxid)
        XCTAssertNil(history[0].timestampEpochSeconds)
    }

    func testBlockCypherUtxosRequirePositiveConfirmations() async throws {
        let json = """
        {
          "hasMore": false,
          "txrefs": [
            {"tx_hash":"\(confirmedTxid)","value":100000000,"confirmations":3,"block_height":120,"tx_output_n":0,"spent":false},
            {"tx_hash":"\(mempoolTxid)","value":200000000,"block_height":120,"tx_output_n":1,"spent":false},
            {"tx_hash":"\(sharedTxid)","value":300000000,"confirmations":null,"block_height":120,"tx_output_n":2,"spent":false},
            {"tx_hash":"\(String(repeating: "dd", count: 32))","value":400000000,"confirmations":0,"block_height":120,"tx_output_n":3,"spent":false}
          ]
        }
        """
        let client = BlockCypherClient(
            baseURL: "https://api.blockcypher.com/v1/doge/main",
            transport: RoutingTransport(routes: ["/addrs/": Data(json.utf8)])
        )
        let utxos = try await client.getUTXOs(address: address)
        XCTAssertEqual(utxos.map(\.txid), [confirmedTxid])
    }

    func testBlockCypherHistoryAggregatesSameTxidDeltas() async throws {
        let json = """
        {
          "hasMore": false,
          "txrefs": [
            {"tx_hash":"\(confirmedTxid)","value":500000000,"confirmations":3,"block_height":120,"tx_input_n":0},
            {"tx_hash":"\(confirmedTxid.uppercased())","value":200000000,"confirmations":3,"block_height":120,"tx_output_n":1}
          ]
        }
        """
        let client = BlockCypherClient(
            baseURL: "https://api.blockcypher.com/v1/doge/main",
            transport: RoutingTransport(routes: ["/addrs/": Data(json.utf8)])
        )
        let history = try await client.getHistory(address: address)
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history[0].id, confirmedTxid)
        XCTAssertEqual(history[0].amountKoinu, -300_000_000)
        XCTAssertFalse(history[0].incoming)
    }

    func testBlockCypherAddressSummaryUsesASingleAddrsRequest() async throws {
        let json = """
        {
          "balance": 850000000,
          "unconfirmed_balance": 20000000,
          "final_balance": 870000000,
          "hasMore": false,
          "unconfirmed_txrefs": [
            {"tx_hash":"\(mempoolTxid)","value":20000000,"tx_output_n":0}
          ],
          "txrefs": [
            {"tx_hash":"\(confirmedTxid)","value":850000000,"confirmations":3,"block_height":120,"tx_output_n":0}
          ]
        }
        """
        let transport = RoutingTransport(routes: ["/addrs/": Data(json.utf8)])
        let client = BlockCypherClient(
            baseURL: "https://api.blockcypher.com/v1/doge/main",
            transport: transport
        )
        let summary = try await client.getAddressSummary(address: address)
        XCTAssertEqual(transport.requested.count, 1)
        XCTAssertTrue(transport.requested[0].contains("/addrs/\(address)?limit=50"))
        XCTAssertFalse(transport.requested[0].contains("/balance"))
        XCTAssertEqual(summary.balance.confirmedKoinu, 850_000_000)
        XCTAssertEqual(summary.balance.unconfirmedKoinu, 20_000_000)
        XCTAssertEqual(summary.balance.totalKoinu, 870_000_000)
        XCTAssertEqual(summary.history.map { $0.txid.lowercased() }, [mempoolTxid, confirmedTxid])
    }

    func testEsploraAddressSummaryStillLoadsBalanceAndHistory() async throws {
        let balanceJson = """
        {
          "chain_stats": {"funded_txo_sum": 300000000, "spent_txo_sum": 0},
          "mempool_stats": {"funded_txo_sum": 0, "spent_txo_sum": 0}
        }
        """
        let historyJson = """
        [\(esploraTx(txid: confirmedTxid, confirmed: true, value: 300_000_000))]
        """
        let transport = RoutingTransport(routes: [
            "/address/\(address)/txs/mempool": Data("[]".utf8),
            "/address/\(address)/txs": Data(historyJson.utf8),
            "/address/\(address)": Data(balanceJson.utf8),
        ])
        let client = EsploraClient(baseURL: "https://example.com", transport: transport)
        let summary = try await client.getAddressSummary(address: address)
        XCTAssertEqual(summary.balance.totalKoinu, 300_000_000)
        XCTAssertEqual(summary.history.map { $0.txid.lowercased() }, [confirmedTxid])
        XCTAssertGreaterThanOrEqual(transport.requested.count, 2)
    }

    func testBlockCypherPaginationCursorStopsWhenHeightDoesNotDecrease() throws {
        XCTAssertEqual(
            BlockCypherPaging.nextBefore(hasMore: true, pagesFetched: 1, lowestBlockHeight: 110, previousLowest: nil),
            111
        )
        XCTAssertNil(
            BlockCypherPaging.nextBefore(hasMore: true, pagesFetched: 2, lowestBlockHeight: 110, previousLowest: 110)
        )
        XCTAssertEqual(
            BlockCypherPaging.nextBefore(hasMore: true, pagesFetched: 2, lowestBlockHeight: 80, previousLowest: 110),
            81
        )
        XCTAssertNil(
            BlockCypherPaging.nextBefore(hasMore: true, pagesFetched: 5, lowestBlockHeight: 50, previousLowest: 80)
        )
        XCTAssertNil(
            BlockCypherPaging.nextBefore(hasMore: false, pagesFetched: 1, lowestBlockHeight: 110, previousLowest: nil)
        )
        let refs: [[String: Any]] = [
            ["block_height": 120],
            ["block_height": 110],
        ]
        XCTAssertEqual(try BlockCypherPaging.lowestBlockHeight(in: refs), 110)
    }

    private func esploraTx(txid: String, confirmed: Bool, value: Int64) -> String {
        """
        {"txid":"\(txid)","vin":[],"vout":[{"scriptpubkey_address":"\(address)","value":\(value)}],"status":{"confirmed":\(confirmed)}}
        """
    }
}

private final class RoutingTransport: HTTPTransport, @unchecked Sendable {
    let routes: [String: Data]
    var requested: [String] = []

    init(routes: [String: Data]) {
        self.routes = routes
    }

    func get(url: URL) async throws -> Data {
        requested.append(url.absoluteString)
        let match = routes.keys.sorted { $0.count > $1.count }.first { url.absoluteString.contains($0) }
        guard let match, let data = routes[match] else {
            throw WalletError.network("Unexpected URL \(url.absoluteString)")
        }
        return data
    }

    func post(url: URL, body: Data, contentType: String) async throws -> Data {
        try await get(url: url)
    }
}
