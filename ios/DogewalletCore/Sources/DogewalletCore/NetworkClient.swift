import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct WalletBalance: Equatable, Sendable {
    public var confirmedKoinu: Int64
    public var unconfirmedKoinu: Int64
    public var totalKoinu: Int64 { confirmedKoinu + unconfirmedKoinu }
}

public struct HistoryItem: Equatable, Identifiable, Sendable {
    public var id: String { txid + ":" + String(amountKoinu) }
    public var txid: String
    public var amountKoinu: Int64
    public var confirmations: Int
    public var timestampEpochSeconds: Int64?
    public var incoming: Bool
}

public protocol HTTPTransport: Sendable {
    func get(url: URL) async throws -> Data
    func post(url: URL, body: Data, contentType: String) async throws -> Data
}

public struct URLSessionTransport: HTTPTransport {
    public init() {}

    public func get(url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("BuckDogewallet/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        try Self.check(response)
        return data
    }

    public func post(url: URL, body: Data, contentType: String) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("BuckDogewallet/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        try Self.check(response)
        return data
    }

    private static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw WalletError.network("Wallet API request failed.")
        }
    }
}

public protocol DogecoinNetworkClient: Sendable {
    func getBalance(address: String) async throws -> WalletBalance
    func getUTXOs(address: String) async throws -> [UTXO]
    func getHistory(address: String) async throws -> [HistoryItem]
    func broadcast(rawTxHex: String) async throws -> String
}

public enum NetworkClientFactory {
    public static func create(baseURL: String, transport: HTTPTransport = URLSessionTransport()) -> DogecoinNetworkClient {
        let trimmed = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.lowercased().contains("blockcypher.com") || trimmed.contains("/v1/doge/") {
            return BlockCypherClient(baseURL: trimmed, transport: transport)
        }
        return EsploraClient(baseURL: trimmed, transport: transport)
    }
}

public struct BlockCypherClient: DogecoinNetworkClient {
    let baseURL: String
    let transport: HTTPTransport

    public func getBalance(address: String) async throws -> WalletBalance {
        let json = try await jsonObject(transport.get(url: url("/addrs/\(address)/balance")))
        return WalletBalance(
            confirmedKoinu: int64(json["balance"]),
            unconfirmedKoinu: int64(json["unconfirmed_balance"])
        )
    }

    public func getUTXOs(address: String) async throws -> [UTXO] {
        let json = try await jsonObject(transport.get(url: url("/addrs/\(address)?unspentOnly=true&limit=2000&includeScript=true")))
        let refs = json["txrefs"] as? [[String: Any]] ?? []
        return refs.compactMap { ref in
            if (ref["spent"] as? Bool) == true { return nil }
            guard let txid = ref["tx_hash"] as? String else { return nil }
            return UTXO(
                txid: txid,
                vout: int(ref["tx_output_n"]),
                valueKoinu: int64(ref["value"]),
                scriptPubKeyHex: ref["script"] as? String
            )
        }
    }

    public func getHistory(address: String) async throws -> [HistoryItem] {
        let json = try await jsonObject(transport.get(url: url("/addrs/\(address)?limit=50")))
        var items: [HistoryItem] = []
        func consume(_ refs: [[String: Any]], unconfirmed: Bool) {
            for ref in refs {
                guard let txid = ref["tx_hash"] as? String else { continue }
                let incoming = int(ref["tx_input_n"], default: -1) < 0
                let value = int64(ref["value"])
                var ts: Int64?
                if let confirmed = ref["confirmed"] as? String {
                    ts = ISO8601DateFormatter().date(from: confirmed).map { Int64($0.timeIntervalSince1970) }
                }
                items.append(
                    HistoryItem(
                        txid: txid,
                        amountKoinu: incoming ? value : -value,
                        confirmations: unconfirmed ? 0 : int(ref["confirmations"]),
                        timestampEpochSeconds: ts,
                        incoming: incoming
                    )
                )
            }
        }
        consume(json["unconfirmed_txrefs"] as? [[String: Any]] ?? [], unconfirmed: true)
        consume(json["txrefs"] as? [[String: Any]] ?? [], unconfirmed: false)
        return items
    }

    public func broadcast(rawTxHex: String) async throws -> String {
        let body = try JSONSerialization.data(withJSONObject: ["tx": rawTxHex])
        let json = try await jsonObject(transport.post(url: url("/txs/push"), body: body, contentType: "application/json"))
        if let tx = json["tx"] as? [String: Any], let hash = tx["hash"] as? String, !hash.isEmpty {
            return hash
        }
        if let hash = json["hash"] as? String, !hash.isEmpty { return hash }
        throw WalletError.network("Broadcast response missing txid.")
    }

    private func url(_ path: String) -> URL {
        URL(string: baseURL + path)!
    }
}

public struct EsploraClient: DogecoinNetworkClient {
    let baseURL: String
    let transport: HTTPTransport

    public func getBalance(address: String) async throws -> WalletBalance {
        let json = try await jsonObject(transport.get(url: url("/address/\(address)")))
        let chain = json["chain_stats"] as? [String: Any] ?? [:]
        let mempool = json["mempool_stats"] as? [String: Any] ?? [:]
        let confirmed = int64(chain["funded_txo_sum"]) - int64(chain["spent_txo_sum"])
        let unconfirmed = int64(mempool["funded_txo_sum"]) - int64(mempool["spent_txo_sum"])
        return WalletBalance(confirmedKoinu: confirmed, unconfirmedKoinu: unconfirmed)
    }

    public func getUTXOs(address: String) async throws -> [UTXO] {
        let data = try await transport.get(url: url("/address/\(address)/utxo"))
        let array = (try JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
        return array.compactMap { item in
            guard let txid = item["txid"] as? String else { return nil }
            return UTXO(txid: txid, vout: int(item["vout"]), valueKoinu: int64(item["value"]))
        }
    }

    public func getHistory(address: String) async throws -> [HistoryItem] {
        let confirmed = try await txArray("/address/\(address)/txs")
        let mempool = (try? await txArray("/address/\(address)/txs/mempool")) ?? []
        return (mempool + confirmed).map { tx in
            historyItem(tx, address: address)
        }
    }

    public func broadcast(rawTxHex: String) async throws -> String {
        let data = try await transport.post(url: url("/tx"), body: Data(rawTxHex.utf8), contentType: "text/plain")
        let txid = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !txid.isEmpty else { throw WalletError.network("Broadcast response missing txid.") }
        return txid
    }

    private func txArray(_ path: String) async throws -> [[String: Any]] {
        let data = try await transport.get(url: url(path))
        return (try JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
    }

    private func historyItem(_ tx: [String: Any], address: String) -> HistoryItem {
        let txid = tx["txid"] as? String ?? ""
        var delta: Int64 = 0
        for vin in tx["vin"] as? [[String: Any]] ?? [] {
            if let prev = vin["prevout"] as? [String: Any], prev["scriptpubkey_address"] as? String == address {
                delta -= int64(prev["value"])
            }
        }
        for vout in tx["vout"] as? [[String: Any]] ?? [] {
            if vout["scriptpubkey_address"] as? String == address {
                delta += int64(vout["value"])
            }
        }
        let status = tx["status"] as? [String: Any] ?? [:]
        let confirmed = status["confirmed"] as? Bool ?? false
        return HistoryItem(
            txid: txid,
            amountKoinu: delta,
            confirmations: confirmed ? 1 : 0,
            timestampEpochSeconds: status["block_time"].map { int64($0) },
            incoming: delta >= 0
        )
    }

    private func url(_ path: String) -> URL {
        URL(string: baseURL + path)!
    }
}

private func jsonObject(_ data: Data) throws -> [String: Any] {
    guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw WalletError.network("Unexpected API response.")
    }
    return json
}

private func int64(_ value: Any?) -> Int64 {
    if let n = value as? Int64 { return n }
    if let n = value as? Int { return Int64(n) }
    if let n = value as? NSNumber { return n.int64Value }
    if let s = value as? String, let n = Int64(s) { return n }
    return 0
}

private func int(_ value: Any?, default defaultValue: Int = 0) -> Int {
    if let n = value as? Int { return n }
    if let n = value as? NSNumber { return n.intValue }
    return defaultValue
}
