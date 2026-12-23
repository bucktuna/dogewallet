import Foundation
#if canImport(CoreFoundation)
import CoreFoundation
#endif

/// SoChain v3 read client. Broadcast is delegated to BlockCypher because SoChain
/// retired `send_tx`. Mainnet BlockCypher 429/5xx falls back to Blockchair.
public final class SoChainClient: DogecoinNetworkClient, @unchecked Sendable {
    public static let maxUtxoPages = 5
    public static let maxHexCache = 256
    public static let blockchairPushURL = "https://api.blockchair.com/dogecoin/push/transaction"

    let baseURL: String
    let network: DogecoinNetwork
    let transport: HTTPTransport
    private let networkCode: String
    private var hexCache: [String: String] = [:]
    private var hexOrder: [String] = []
    private let cacheLock = NSLock()

    public init(baseURL: String, network: DogecoinNetwork, transport: HTTPTransport) {
        self.baseURL = baseURL
        self.network = network
        self.transport = transport
        self.networkCode = network.isTestnet ? "DOGETEST" : "DOGE"
    }

    public func getBalance(address: String) async throws -> WalletBalance {
        let data = try await sochainData(path: "/balance/\(networkCode)/\(address)")
        let confirmed = try Amount.parseSignedDoge(try decimal(data["confirmed"], field: "confirmed"))
        let unconfirmed = try Amount.parseSignedDoge(try decimal(data["unconfirmed"], field: "unconfirmed"))
        try Amount.requireMoneyRange(confirmed)
        guard unconfirmed >= -Amount.maxMoneyKoinu, unconfirmed <= Amount.maxMoneyKoinu else {
            throw WalletError.invalidAmount
        }
        return WalletBalance(confirmedKoinu: confirmed, unconfirmedKoinu: unconfirmed)
    }

    public func getHistory(address: String) async throws -> [HistoryItem] {
        let data = try await sochainData(path: "/transactions/\(networkCode)/\(address)/1")
        let transactions = data["transactions"] as? [[String: Any]] ?? []
        var items: [HistoryItem] = []
        var seen = Set<String>()
        for tx in transactions {
            guard let txid = tx["hash"] as? String else {
                throw WalletError.network("Transaction hash is missing.")
            }
            let key = txid.lowercased()
            if !seen.insert(key).inserted { continue }
            let amount = try Amount.parseSignedDoge(try decimal(tx["balance_change"], field: "balance_change"))
            let block = try optionalInt64(tx["block"], field: "block")
            let confirmed = (block ?? 0) > 0
            items.append(
                HistoryItem(
                    txid: txid,
                    amountKoinu: amount,
                    confirmations: confirmed ? 1 : 0,
                    timestampEpochSeconds: try optionalInt64(tx["time"], field: "time"),
                    incoming: amount >= 0
                )
            )
        }
        return items
    }

    public func getAddressSummary(address: String) async throws -> AddressSummary {
        async let balance = getBalance(address: address)
        async let history = getHistory(address: address)
        return try await AddressSummary(balance: balance, history: history)
    }

    public func getUTXOs(address: String) async throws -> [UTXO] {
        var utxos: [UTXO] = []
        for page in 1...Self.maxUtxoPages {
            let data = try await sochainData(path: "/unspent_outputs/\(networkCode)/\(address)/\(page)")
            let outputs = data["outputs"] as? [[String: Any]] ?? []
            if outputs.isEmpty { break }
            for output in outputs {
                guard let txid = output["hash"] as? String else {
                    throw WalletError.network("UTXO txid is missing.")
                }
                if let hex = output["tx_hex"] as? String {
                    cacheHex(txid, hex)
                }
                let block = try optionalInt64(output["block"], field: "block")
                if (block ?? 0) <= 0 { continue }
                let value = try Amount.parseSignedDoge(try decimal(output["value"], field: "value"))
                try Amount.requireMoneyRange(value)
                let utxo = UTXO(
                    txid: txid,
                    vout: try strictInt(output["index"], field: "index"),
                    valueKoinu: value,
                    scriptPubKeyHex: output["script"] as? String
                )
                try CoinSelection.validateUtxo(utxo)
                utxos.append(utxo)
            }
        }
        return ExplorerUTXO.dedupe(utxos)
    }

    public func getRawTransactionHex(txid: String) async throws -> String {
        guard Outpoint.isValidTxid(txid) else { throw WalletError.invalidOutpoint }
        if let cached = cachedHex(txid) { return cached }
        if let data = try? await sochainData(path: "/transaction/\(networkCode)/\(txid)"),
           let hex = data["tx_hex"] as? String {
            let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                cacheHex(txid, trimmed)
                return trimmed
            }
        }
        let json = try await jsonObject(
            transport.get(url: url("\(blockCypherBase())/txs/\(txid)?includeHex=true", absolute: true))
        )
        guard let hex = json["hex"] as? String else {
            throw WalletError.network("Previous transaction hex is missing.")
        }
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw WalletError.network("Previous transaction hex is missing.") }
        cacheHex(txid, trimmed)
        return trimmed
    }

    public func broadcast(rawTxHex: String) async throws -> String {
        let localTxid = try BroadcastTxid.fromRawHex(rawTxHex)
        do {
            return try await broadcastBlockCypher(rawTxHex)
        } catch {
            if BroadcastTxid.isAlreadyAccepted(errorMessage: error.localizedDescription, expectedTxid: localTxid) {
                return localTxid
            }
            if network.isTestnet || !Self.shouldFallbackToBlockchair(error.localizedDescription) {
                throw error
            }
            do {
                return try await broadcastBlockchair(rawTxHex)
            } catch {
                if BroadcastTxid.isAlreadyAccepted(errorMessage: error.localizedDescription, expectedTxid: localTxid) {
                    return localTxid
                }
                throw error
            }
        }
    }

    public static func shouldFallbackToBlockchair(_ message: String?) -> Bool {
        guard let code = httpStatus(message) else { return false }
        return code == 429 || (500...599).contains(code)
    }

    public static func httpStatus(_ message: String?) -> Int? {
        guard let message, message.hasPrefix("HTTP ") else { return nil }
        let digits = message.dropFirst(5).prefix(while: \.isNumber)
        return Int(digits)
    }

    private func broadcastBlockCypher(_ rawTxHex: String) async throws -> String {
        let body = try JSONSerialization.data(withJSONObject: ["tx": rawTxHex])
        let json = try await jsonObject(
            transport.post(
                url: url("\(blockCypherBase())/txs/push", absolute: true),
                body: body,
                contentType: "application/json"
            )
        )
        if let tx = json["tx"] as? [String: Any], let hash = tx["hash"] as? String, !hash.isEmpty {
            return hash
        }
        if let hash = json["hash"] as? String, !hash.isEmpty { return hash }
        throw WalletError.network("Broadcast response missing txid.")
    }

    private func broadcastBlockchair(_ rawTxHex: String) async throws -> String {
        let body = try JSONSerialization.data(withJSONObject: ["data": rawTxHex])
        let json = try await jsonObject(
            transport.post(
                url: url(Self.blockchairPushURL, absolute: true),
                body: body,
                contentType: "application/json"
            )
        )
        let data = json["data"] as? [String: Any] ?? json
        if let hash = data["transaction_hash"] as? String, !hash.isEmpty { return hash }
        if let hash = data["hash"] as? String, !hash.isEmpty { return hash }
        throw WalletError.network("Broadcast response missing txid.")
    }

    private func blockCypherBase() -> String {
        network.isTestnet ? ApiBackend.legacyBlockCypherTestnet : ApiBackend.legacyBlockCypherMainnet
    }

    private func sochainData(path: String) async throws -> [String: Any] {
        let json = try await jsonObject(transport.get(url: url(path)))
        if let status = json["status"] as? String, status.lowercased() != "success" {
            throw WalletError.network("SoChain request failed.")
        }
        guard let data = json["data"] as? [String: Any] else {
            throw WalletError.network("SoChain response missing data.")
        }
        return data
    }

    private func url(_ path: String, absolute: Bool = false) throws -> URL {
        let combined = try ApiURL.requireHttps(absolute ? path : baseURL + path)
        guard let url = URL(string: combined) else {
            throw WalletError.network("Invalid API URL.")
        }
        return url
    }

    private func cacheHex(_ txid: String, _ hex: String) {
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let key = txid.lowercased()
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if hexCache[key] != nil {
            hexOrder.removeAll { $0 == key }
        }
        hexCache[key] = trimmed
        hexOrder.append(key)
        while hexOrder.count > Self.maxHexCache {
            let eldest = hexOrder.removeFirst()
            hexCache.removeValue(forKey: eldest)
        }
    }

    private func cachedHex(_ txid: String) -> String? {
        let key = txid.lowercased()
        cacheLock.lock()
        defer { cacheLock.unlock() }
        guard let hex = hexCache[key] else { return nil }
        hexOrder.removeAll { $0 == key }
        hexOrder.append(key)
        return hex
    }
}

private func decimal(_ value: Any?, field: String) throws -> String {
    guard let value, !(value is NSNull) else {
        throw WalletError.network("Missing decimal field \(field).")
    }
    if let string = value as? String { return string }
    if let number = value as? NSNumber {
        #if canImport(CoreFoundation)
        if CFGetTypeID(number) == CFBooleanGetTypeID() {
            throw WalletError.network("Boolean is not a valid decimal for \(field).")
        }
        #endif
        let type = String(cString: number.objCType)
        if type == "d" || type == "f" {
            throw WalletError.network("Floating-point value is not a valid decimal for \(field).")
        }
        return number.stringValue
    }
    throw WalletError.network("Expected a decimal string for \(field).")
}

private func optionalInt64(_ value: Any?, field: String) throws -> Int64? {
    guard let value, !(value is NSNull) else { return nil }
    return try strictInt64(value, field: field)
}
