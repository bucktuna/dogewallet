import Foundation

/// Keeps a just-broadcast outgoing transaction visible, and prevents a stale
/// explorer balance from snapping back up, until the API indexes that txid.
public final class PendingOutgoingSends: @unchecked Sendable {
    public static let defaultTTL: TimeInterval = 15 * 60

    private let ttl: TimeInterval
    private let lock = NSLock()
    private var pending: [String: PendingOutgoing] = [:]

    public init(ttl: TimeInterval = PendingOutgoingSends.defaultTTL) {
        self.ttl = ttl
    }

    public func record(
        txid: String,
        spentKoinu: Int64,
        timestampEpochSeconds: Int64,
        now: Date = Date()
    ) {
        lock.lock()
        defer { lock.unlock() }
        prune(now: now)
        pending[txid.lowercased()] = PendingOutgoing(
            txid: txid,
            spentKoinu: spentKoinu,
            timestampEpochSeconds: timestampEpochSeconds,
            recordedAt: now
        )
    }

    public func merge(
        apiBalanceKoinu: Int64,
        apiHistory: [HistoryItem],
        now: Date = Date()
    ) -> MergedWalletSurface {
        lock.lock()
        defer { lock.unlock() }
        prune(now: now)
        let indexed = Set(apiHistory.map { $0.txid.lowercased() })
        pending = pending.filter { !indexed.contains($0.key) }
        let unindexed = Array(pending.values)
        let pendingItems = unindexed.map { $0.historyItem() }
        let history = pendingItems + apiHistory.filter { pending[$0.txid.lowercased()] == nil }
        let balance: Int64
        if unindexed.isEmpty {
            balance = apiBalanceKoinu
        } else {
            let unindexedSpentSum = unindexed.reduce(Int64(0)) { sum, item in
                (try? Amount.add(sum, item.spentKoinu)) ?? Int64.max
            }
            let remaining = (try? Amount.subtract(apiBalanceKoinu, unindexedSpentSum)) ?? 0
            balance = max(0, remaining)
        }
        return MergedWalletSurface(balanceKoinu: balance, history: history)
    }

    public func hasUnindexed() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return !pending.isEmpty
    }

    public func clear() {
        lock.lock()
        pending.removeAll()
        lock.unlock()
    }

    private func prune(now: Date) {
        pending = pending.filter { now.timeIntervalSince($0.value.recordedAt) < ttl }
    }
}

public struct PendingOutgoing: Equatable, Sendable {
    public var txid: String
    public var spentKoinu: Int64
    public var timestampEpochSeconds: Int64
    public var recordedAt: Date

    public func historyItem() -> HistoryItem {
        HistoryItem(
            txid: txid,
            amountKoinu: -spentKoinu,
            confirmations: 0,
            timestampEpochSeconds: timestampEpochSeconds,
            incoming: false
        )
    }
}

public struct MergedWalletSurface: Equatable, Sendable {
    public var balanceKoinu: Int64
    public var history: [HistoryItem]
}
