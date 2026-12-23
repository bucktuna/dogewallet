import Foundation

/// Remembers outpoints spent by a successful broadcast so the next send does not
/// reuse them while the explorer UTXO cache is still stale.
public final class RecentlySpentOutpoints: @unchecked Sendable {
    public static let defaultTTL: TimeInterval = 15 * 60

    private let ttl: TimeInterval
    private let lock = NSLock()
    private var recordedAt: [String: Date] = [:]

    public init(ttl: TimeInterval = RecentlySpentOutpoints.defaultTTL) {
        self.ttl = ttl
    }

    public func record(_ utxos: [UTXO], now: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        prune(now: now)
        for utxo in utxos {
            recordedAt[Self.key(utxo)] = now
        }
    }

    public func filter(_ utxos: [UTXO], now: Date = Date()) -> [UTXO] {
        lock.lock()
        defer { lock.unlock() }
        prune(now: now)
        let present = Set(utxos.map(Self.key))
        recordedAt = recordedAt.filter { present.contains($0.key) }
        return utxos.filter { recordedAt[Self.key($0)] == nil }
    }

    public func clear() {
        lock.lock()
        recordedAt.removeAll()
        lock.unlock()
    }

    private func prune(now: Date) {
        recordedAt = recordedAt.filter { now.timeIntervalSince($0.value) < ttl }
    }

    public static func key(_ utxo: UTXO) -> String {
        "\(utxo.txid.lowercased()):\(utxo.vout)"
    }
}
