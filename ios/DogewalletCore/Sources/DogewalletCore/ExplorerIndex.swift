import Foundation

public enum ExplorerHistory {
    public static func merge(unconfirmed: [HistoryItem], confirmed: [HistoryItem]) -> [HistoryItem] {
        var confirmedByTxid: [String: HistoryItem] = [:]
        var confirmedOrder: [String] = []
        for item in confirmed {
            let key = item.txid.lowercased()
            if confirmedByTxid[key] == nil {
                confirmedOrder.append(key)
                confirmedByTxid[key] = item
            }
        }

        var seenUnconfirmed = Set<String>()
        var merged: [HistoryItem] = []
        for item in unconfirmed {
            let key = item.txid.lowercased()
            if confirmedByTxid[key] != nil { continue }
            if seenUnconfirmed.insert(key).inserted {
                merged.append(item)
            }
        }
        for key in confirmedOrder {
            if let item = confirmedByTxid[key] {
                merged.append(item)
            }
        }
        return merged
    }
}

public enum ExplorerUTXO {
    public static func dedupe(_ utxos: [UTXO]) -> [UTXO] {
        var seen = Set<String>()
        return utxos.filter { utxo in
            seen.insert("\(utxo.txid.lowercased()):\(utxo.vout)").inserted
        }
    }

    public static func isConfirmedEsplora(_ item: [String: Any]) -> Bool {
        let status = item["status"] as? [String: Any] ?? [:]
        return status["confirmed"] as? Bool == true
    }
}

public enum BlockCypherPaging {
    public static let maxPages = 5

    public static func lowestBlockHeight(in txrefs: [[String: Any]]) throws -> Int? {
        var lowest: Int?
        for ref in txrefs {
            guard ref["block_height"] != nil else { continue }
            let height = try strictInt(ref["block_height"], field: "block_height")
            if lowest == nil || height < lowest! {
                lowest = height
            }
        }
        return lowest
    }

    public static func nextBefore(
        hasMore: Bool,
        pagesFetched: Int,
        lowestBlockHeight: Int?,
        previousLowest: Int?
    ) -> Int? {
        guard hasMore, pagesFetched < maxPages, let lowest = lowestBlockHeight else { return nil }
        guard lowest > 0 else { return nil }
        let next = lowest + 1
        if let previousLowest {
            let previousBefore = previousLowest > 0 ? previousLowest + 1 : previousLowest
            if next == previousBefore || lowest >= previousLowest { return nil }
        }
        return next
    }
}
