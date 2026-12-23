import Foundation
#if canImport(CoreFoundation)
import CoreFoundation
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct WalletBalance: Equatable, Sendable {
    public var confirmedKoinu: Int64
    public var unconfirmedKoinu: Int64
    public var totalKoinu: Int64 {
        (try? Amount.add(confirmedKoinu, unconfirmedKoinu)) ?? Int64.max
    }
}

public struct HistoryItem: Equatable, Identifiable, Sendable {
    public var id: String { txid.lowercased() }
    public var txid: String
    public var amountKoinu: Int64
    public var confirmations: Int
    public var timestampEpochSeconds: Int64?
    public var incoming: Bool
}

public struct AddressSummary: Equatable, Sendable {
    public var balance: WalletBalance
    public var history: [HistoryItem]

    public init(balance: WalletBalance, history: [HistoryItem]) {
        self.balance = balance
        self.history = history
    }
}

public protocol HTTPTransport: Sendable {
    func get(url: URL) async throws -> Data
    func post(url: URL, body: Data, contentType: String) async throws -> Data
}

public final class RedirectBlockingSessionDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

public struct URLSessionTransport: HTTPTransport {
    public init() {}

    private static let redirectDelegate = RedirectBlockingSessionDelegate()
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        return URLSession(configuration: configuration, delegate: redirectDelegate, delegateQueue: nil)
    }()

    public func get(url: URL) async throws -> Data {
        _ = try ApiURL.requireHttps(url.absoluteString)
        var request = URLRequest(url: url)
        request.setValue("BuckDogewallet/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        do {
            return try await Self.fetch(request)
        } catch {
            guard HTTPRateLimit.isRateLimited(error.localizedDescription) else { throw error }
            try await Task.sleep(nanoseconds: HTTPRateLimit.getRetryDelayNanoseconds)
            return try await Self.fetch(request)
        }
    }

    public func post(url: URL, body: Data, contentType: String) async throws -> Data {
        _ = try ApiURL.requireHttps(url.absoluteString)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("BuckDogewallet/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        return try await Self.fetch(request)
    }

    private static func fetch(_ request: URLRequest) async throws -> Data {
        #if canImport(FoundationNetworking)
        let (data, response) = try await session.data(for: request)
        try HTTPResponseLimit.requireBody(data)
        try check(response, body: data)
        return data
        #else
        let (bytes, response) = try await session.bytes(for: request)
        var data = Data()
        if let http = response as? HTTPURLResponse, http.expectedContentLength > 0 {
            data.reserveCapacity(min(Int(http.expectedContentLength), HTTPResponseLimit.maxBytes))
        }
        var chunk = Data()
        chunk.reserveCapacity(8_192)
        for try await byte in bytes {
            chunk.append(byte)
            if chunk.count == 8_192 {
                try HTTPResponseLimit.append(chunk, onto: &data)
                chunk.removeAll(keepingCapacity: true)
            }
        }
        if !chunk.isEmpty {
            try HTTPResponseLimit.append(chunk, onto: &data)
        }
        try HTTPResponseLimit.requireBody(data)
        try check(response, body: data)
        return data
        #endif
    }

    private static func check(_ response: URLResponse, body: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw WalletError.network("Wallet API request failed.")
        }
        try HTTPResponseLimit.requireContentLength(http.expectedContentLength)
        guard (200..<300).contains(http.statusCode) else {
            let text = String(decoding: body, as: UTF8.self)
            throw WalletError.network(HTTPErrorBody.message(code: http.statusCode, body: text))
        }
    }
}

public protocol DogecoinNetworkClient: Sendable {
    func getBalance(address: String) async throws -> WalletBalance
    func getUTXOs(address: String) async throws -> [UTXO]
    func getHistory(address: String) async throws -> [HistoryItem]
    func getAddressSummary(address: String) async throws -> AddressSummary
    func getRawTransactionHex(txid: String) async throws -> String
    func broadcast(rawTxHex: String) async throws -> String
}

public extension DogecoinNetworkClient {
    func getAddressSummary(address: String) async throws -> AddressSummary {
        async let balance = getBalance(address: address)
        async let history = getHistory(address: address)
        return try await AddressSummary(balance: balance, history: history)
    }
}

public enum NetworkClientFactory {
    public static func create(
        baseURL: String,
        network: DogecoinNetwork = .mainnet,
        transport: HTTPTransport = URLSessionTransport()
    ) throws -> DogecoinNetworkClient {
        let trimmed = try ApiURL.requireHttps(baseURL)
        if ApiBackend.isSoChain(trimmed) {
            return SoChainClient(baseURL: trimmed, network: network, transport: transport)
        }
        if ApiBackend.isBlockCypher(trimmed) {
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
        let confirmed = try strictInt64(json["balance"], field: "balance")
        let unconfirmed = try strictInt64(json["unconfirmed_balance"], field: "unconfirmed_balance")
        try Amount.requireMoneyRange(confirmed)
        return WalletBalance(confirmedKoinu: confirmed, unconfirmedKoinu: unconfirmed)
    }

    public func getUTXOs(address: String) async throws -> [UTXO] {
        var utxos: [UTXO] = []
        var before: Int?
        var previousLowest: Int?
        var pagesFetched = 0
        while pagesFetched < BlockCypherPaging.maxPages {
            var path = "/addrs/\(address)?unspentOnly=true&limit=2000&includeScript=true"
            if let before {
                path += "&before=\(before)"
            }
            let json = try await jsonObject(transport.get(url: url(path)))
            pagesFetched += 1
            let refs = json["txrefs"] as? [[String: Any]] ?? []
            for ref in refs {
                if (ref["spent"] as? Bool) == true { continue }
                guard let confirmationsValue = ref["confirmations"], !(confirmationsValue is NSNull) else {
                    continue
                }
                if try strictInt(confirmationsValue, field: "confirmations") < 1 {
                    continue
                }
                guard let txid = ref["tx_hash"] as? String else {
                    throw WalletError.network("UTXO txid is missing.")
                }
                let utxo = UTXO(
                    txid: txid,
                    vout: try strictInt(ref["tx_output_n"], field: "tx_output_n"),
                    valueKoinu: try strictInt64(ref["value"], field: "value"),
                    scriptPubKeyHex: ref["script"] as? String
                )
                try CoinSelection.validateUtxo(utxo)
                utxos.append(utxo)
            }
            let lowest = try BlockCypherPaging.lowestBlockHeight(in: refs)
            let next = BlockCypherPaging.nextBefore(
                hasMore: json["hasMore"] as? Bool == true,
                pagesFetched: pagesFetched,
                lowestBlockHeight: lowest,
                previousLowest: previousLowest
            )
            guard let next else { break }
            previousLowest = lowest
            before = next
        }
        return ExplorerUTXO.dedupe(utxos)
    }

    public func getAddressSummary(address: String) async throws -> AddressSummary {
        let json = try await jsonObject(transport.get(url: url("/addrs/\(address)?limit=50")))
        let confirmed = try strictInt64(json["balance"], field: "balance")
        let unconfirmedBalance = try strictInt64(json["unconfirmed_balance"], field: "unconfirmed_balance")
        try Amount.requireMoneyRange(confirmed)
        let balance = WalletBalance(confirmedKoinu: confirmed, unconfirmedKoinu: unconfirmedBalance)
        let unconfirmed = try historyItems(json["unconfirmed_txrefs"] as? [[String: Any]] ?? [], unconfirmed: true)
        let confirmedHistory = try historyItems(json["txrefs"] as? [[String: Any]] ?? [], unconfirmed: false)
        return AddressSummary(
            balance: balance,
            history: ExplorerHistory.merge(unconfirmed: unconfirmed, confirmed: confirmedHistory)
        )
    }

    public func getHistory(address: String) async throws -> [HistoryItem] {
        var unconfirmed: [HistoryItem] = []
        var confirmed: [HistoryItem] = []
        var before: Int?
        var previousLowest: Int?
        var pagesFetched = 0
        while pagesFetched < BlockCypherPaging.maxPages {
            var path = "/addrs/\(address)?limit=50"
            if let before {
                path += "&before=\(before)"
            }
            let json = try await jsonObject(transport.get(url: url(path)))
            pagesFetched += 1
            if pagesFetched == 1 {
                unconfirmed.append(contentsOf: try historyItems(json["unconfirmed_txrefs"] as? [[String: Any]] ?? [], unconfirmed: true))
            }
            let refs = json["txrefs"] as? [[String: Any]] ?? []
            confirmed.append(contentsOf: try historyItems(refs, unconfirmed: false))
            let lowest = try BlockCypherPaging.lowestBlockHeight(in: refs)
            let next = BlockCypherPaging.nextBefore(
                hasMore: json["hasMore"] as? Bool == true,
                pagesFetched: pagesFetched,
                lowestBlockHeight: lowest,
                previousLowest: previousLowest
            )
            guard let next else { break }
            previousLowest = lowest
            before = next
        }
        return ExplorerHistory.merge(unconfirmed: unconfirmed, confirmed: confirmed)
    }

    private func historyItems(_ refs: [[String: Any]], unconfirmed: Bool) throws -> [HistoryItem] {
        var order: [String] = []
        var byTxid: [String: HistoryItem] = [:]
        for ref in refs {
            guard let txid = ref["tx_hash"] as? String else { continue }
            let key = txid.lowercased()
            let inputN = ref["tx_input_n"] == nil ? -1 : try strictInt(ref["tx_input_n"], field: "tx_input_n")
            let incoming = inputN < 0
            let value = try strictInt64(ref["value"], field: "value")
            try Amount.requireMoneyRange(value)
            let delta = incoming ? value : try Amount.subtract(0, value)
            var ts: Int64?
            if let confirmed = ref["confirmed"] as? String {
                ts = ISO8601DateFormatter().date(from: confirmed).map { Int64($0.timeIntervalSince1970) }
            }
            let confirmations = unconfirmed ? 0 : try strictInt(ref["confirmations"], field: "confirmations")
            if var existing = byTxid[key] {
                existing.amountKoinu = try Amount.add(existing.amountKoinu, delta)
                existing.incoming = existing.amountKoinu >= 0
                existing.confirmations = max(existing.confirmations, confirmations)
                if existing.timestampEpochSeconds == nil {
                    existing.timestampEpochSeconds = ts
                }
                byTxid[key] = existing
            } else {
                order.append(key)
                byTxid[key] = HistoryItem(
                    txid: txid,
                    amountKoinu: delta,
                    confirmations: confirmations,
                    timestampEpochSeconds: ts,
                    incoming: delta >= 0
                )
            }
        }
        return order.compactMap { byTxid[$0] }
    }

    public func getRawTransactionHex(txid: String) async throws -> String {
        guard Outpoint.isValidTxid(txid) else { throw WalletError.invalidOutpoint }
        let json = try await jsonObject(transport.get(url: url("/txs/\(txid)?includeHex=true")))
        guard let hex = json["hex"] as? String else {
            throw WalletError.network("Previous transaction hex is missing.")
        }
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw WalletError.network("Previous transaction hex is missing.") }
        return trimmed
    }

    public func broadcast(rawTxHex: String) async throws -> String {
        let localTxid = try BroadcastTxid.fromRawHex(rawTxHex)
        do {
            let body = try JSONSerialization.data(withJSONObject: ["tx": rawTxHex])
            let json = try await jsonObject(transport.post(url: url("/txs/push"), body: body, contentType: "application/json"))
            if let tx = json["tx"] as? [String: Any], let hash = tx["hash"] as? String, !hash.isEmpty {
                return hash
            }
            if let hash = json["hash"] as? String, !hash.isEmpty { return hash }
            throw WalletError.network("Broadcast response missing txid.")
        } catch {
            if BroadcastTxid.isAlreadyAccepted(errorMessage: error.localizedDescription, expectedTxid: localTxid) {
                return localTxid
            }
            throw error
        }
    }

    private func url(_ path: String) throws -> URL {
        let combined = try ApiURL.requireHttps(baseURL + path)
        guard let url = URL(string: combined) else {
            throw WalletError.network("Invalid API URL.")
        }
        return url
    }
}

public struct EsploraClient: DogecoinNetworkClient {
    let baseURL: String
    let transport: HTTPTransport

    public func getBalance(address: String) async throws -> WalletBalance {
        let json = try await jsonObject(transport.get(url: url("/address/\(address)")))
        let chain = json["chain_stats"] as? [String: Any] ?? [:]
        let mempool = json["mempool_stats"] as? [String: Any] ?? [:]
        let confirmed = try Amount.subtract(
            try strictInt64(chain["funded_txo_sum"], field: "funded_txo_sum"),
            try strictInt64(chain["spent_txo_sum"], field: "spent_txo_sum")
        )
        let unconfirmed = try Amount.subtract(
            try strictInt64(mempool["funded_txo_sum"], field: "funded_txo_sum"),
            try strictInt64(mempool["spent_txo_sum"], field: "spent_txo_sum")
        )
        return WalletBalance(confirmedKoinu: confirmed, unconfirmedKoinu: unconfirmed)
    }

    public func getUTXOs(address: String) async throws -> [UTXO] {
        let data = try await transport.get(url: url("/address/\(address)/utxo"))
        guard let array = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw WalletError.network("Unexpected API response.")
        }
        var utxos: [UTXO] = []
        for item in array {
            guard let txid = item["txid"] as? String else {
                throw WalletError.network("UTXO txid is missing.")
            }
            let utxo = UTXO(
                txid: txid,
                vout: try strictInt(item["vout"], field: "vout"),
                valueKoinu: try strictInt64(item["value"], field: "value")
            )
            try CoinSelection.validateUtxo(utxo)
            guard ExplorerUTXO.isConfirmedEsplora(item) else { continue }
            utxos.append(utxo)
        }
        return ExplorerUTXO.dedupe(utxos)
    }

    public func getHistory(address: String) async throws -> [HistoryItem] {
        let confirmedTxs = try await txArray("/address/\(address)/txs")
        let mempoolTxs = (try? await txArray("/address/\(address)/txs/mempool")) ?? []
        let mempool = try mempoolTxs.map { try historyItem($0, address: address) }
        let confirmed = try confirmedTxs.map { try historyItem($0, address: address) }
        return ExplorerHistory.merge(unconfirmed: mempool, confirmed: confirmed)
    }

    public func getRawTransactionHex(txid: String) async throws -> String {
        guard Outpoint.isValidTxid(txid) else { throw WalletError.invalidOutpoint }
        let data = try await transport.get(url: url("/tx/\(txid)/hex"))
        let hex = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hex.isEmpty else { throw WalletError.network("Previous transaction hex is missing.") }
        return hex
    }

    public func broadcast(rawTxHex: String) async throws -> String {
        let localTxid = try BroadcastTxid.fromRawHex(rawTxHex)
        do {
            let data = try await transport.post(url: url("/tx"), body: Data(rawTxHex.utf8), contentType: "text/plain")
            let txid = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !txid.isEmpty else { throw WalletError.network("Broadcast response missing txid.") }
            return txid
        } catch {
            if BroadcastTxid.isAlreadyAccepted(errorMessage: error.localizedDescription, expectedTxid: localTxid) {
                return localTxid
            }
            throw error
        }
    }

    private func txArray(_ path: String) async throws -> [[String: Any]] {
        let data = try await transport.get(url: url(path))
        guard let array = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw WalletError.network("Unexpected API response.")
        }
        return array
    }

    private func historyItem(_ tx: [String: Any], address: String) throws -> HistoryItem {
        let txid = tx["txid"] as? String ?? ""
        var delta: Int64 = 0
        for vin in tx["vin"] as? [[String: Any]] ?? [] {
            if let prev = vin["prevout"] as? [String: Any], prev["scriptpubkey_address"] as? String == address {
                let value = try strictInt64(prev["value"], field: "value")
                try Amount.requireMoneyRange(value)
                delta = try Amount.subtract(delta, value)
            }
        }
        for vout in tx["vout"] as? [[String: Any]] ?? [] {
            if vout["scriptpubkey_address"] as? String == address {
                let value = try strictInt64(vout["value"], field: "value")
                try Amount.requireMoneyRange(value)
                delta = try Amount.add(delta, value)
            }
        }
        let status = tx["status"] as? [String: Any] ?? [:]
        let confirmed = status["confirmed"] as? Bool ?? false
        var timestamp: Int64?
        if let blockTime = status["block_time"], !(blockTime is NSNull) {
            timestamp = try strictInt64(blockTime, field: "block_time")
        }
        return HistoryItem(
            txid: txid,
            amountKoinu: delta,
            confirmations: confirmed ? 1 : 0,
            timestampEpochSeconds: timestamp,
            incoming: delta >= 0
        )
    }

    private func url(_ path: String) throws -> URL {
        let combined = try ApiURL.requireHttps(baseURL + path)
        guard let url = URL(string: combined) else {
            throw WalletError.network("Invalid API URL.")
        }
        return url
    }
}

func jsonObject(_ data: Data) throws -> [String: Any] {
    guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw WalletError.network("Unexpected API response.")
    }
    return json
}

func strictInt64(_ value: Any?, field: String) throws -> Int64 {
    guard let value else {
        throw WalletError.network("Missing integer field \(field).")
    }
    guard let number = value as? NSNumber else {
        throw WalletError.network("Expected an integer for \(field).")
    }
    #if canImport(CoreFoundation)
    if CFGetTypeID(number) == CFBooleanGetTypeID() {
        throw WalletError.network("Boolean is not a valid integer for \(field).")
    }
    #endif
    let type = String(cString: number.objCType)
    if type == "d" || type == "f" {
        throw WalletError.network("Floating-point value is not a valid integer for \(field).")
    }
    let intValue = number.int64Value
    if number.compare(NSNumber(value: intValue)) != .orderedSame {
        throw WalletError.network("Integer \(field) is out of range.")
    }
    return intValue
}

func strictInt(_ value: Any?, field: String) throws -> Int {
    let int64 = try strictInt64(value, field: field)
    guard let intValue = Int(exactly: int64) else {
        throw WalletError.network("Integer \(field) is out of range.")
    }
    return intValue
}
