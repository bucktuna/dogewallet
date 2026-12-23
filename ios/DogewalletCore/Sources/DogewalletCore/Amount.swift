import Foundation

public enum Amount {
    public static let koinuPerDoge: Int64 = 100_000_000
    public static let dustKoinu: Int64 = 1_000_000
    public static let hardDustKoinu: Int64 = 100_000
    public static let feeKoinuPerByte: Int64 = 10_000
    public static let minTxFeeKoinu: Int64 = 1_000_000 // 0.01 DOGE minimum relay fee
    public static let maxTxFeeKoinu: Int64 = 10_000_000_000 // 100 DOGE, Dogecoin Core DEFAULT_TRANSACTION_MAXFEE
    public static let highTxFeePerKb: Int64 = 1_000_000_000 // 10 DOGE/kB
    public static let highTxFeeKoinu: Int64 = 100_000_000 // 1 DOGE
    public static let maxMoneyKoinu: Int64 = 1_000_000_000_000_000_000 // 10^18 koinu, Dogecoin Core MAX_MONEY

    public static func parseDoge(_ input: String) throws -> Int64 {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw WalletError.invalidAmount }
        guard text.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F }) else {
            throw WalletError.invalidAmount
        }
        guard !text.hasPrefix("+"), !text.hasPrefix("-") else { throw WalletError.invalidAmount }
        let pattern = #"^[0-9]+(\.[0-9]{1,8})?$"#
        guard text.range(of: pattern, options: .regularExpression) != nil else {
            throw WalletError.invalidAmount
        }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, let whole = Int64(parts[0]) else { throw WalletError.invalidAmount }
        var frac = "00000000"
        if parts.count == 2 {
            frac = parts[1] + String(repeating: "0", count: 8 - parts[1].count)
        }
        guard let fracValue = Int64(frac) else { throw WalletError.invalidAmount }
        let scaled = try multiply(whole, koinuPerDoge)
        let total = try add(scaled, fracValue)
        guard total > 0 else { throw WalletError.invalidAmount }
        try requireMoneyRange(total)
        return total
    }

    /// Parse a signed decimal DOGE string into koinu without floating point.
    /// Zero and negative values are allowed so SoChain unconfirmed balances work.
    public static func parseSignedDoge(_ input: String) throws -> Int64 {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw WalletError.invalidAmount }
        guard text.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F }) else {
            throw WalletError.invalidAmount
        }
        let negative = text.hasPrefix("-")
        let unsigned = negative ? String(text.dropFirst()) : text
        guard !unsigned.isEmpty, !unsigned.hasPrefix("+"), !unsigned.hasPrefix("-") else {
            throw WalletError.invalidAmount
        }
        let pattern = #"^[0-9]+(\.[0-9]{1,8})?$"#
        guard unsigned.range(of: pattern, options: .regularExpression) != nil else {
            throw WalletError.invalidAmount
        }
        let parts = unsigned.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, let whole = Int64(parts[0]) else { throw WalletError.invalidAmount }
        var frac = "00000000"
        if parts.count == 2 {
            frac = parts[1] + String(repeating: "0", count: 8 - parts[1].count)
        }
        guard let fracValue = Int64(frac) else { throw WalletError.invalidAmount }
        let scaled = try multiply(whole, koinuPerDoge)
        let total = try add(scaled, fracValue)
        guard total <= maxMoneyKoinu else { throw WalletError.invalidAmount }
        return negative ? -total : total
    }

    public static func formatDoge(_ koinu: Int64) -> String {
        let sign = koinu < 0 ? "-" : ""
        let absValue: Int64
        if koinu == Int64.min {
            absValue = Int64.max
        } else {
            absValue = koinu < 0 ? -koinu : koinu
        }
        let whole = absValue / koinuPerDoge
        let frac = absValue % koinuPerDoge
        if frac == 0 { return "\(sign)\(whole)" }
        var fracText = String(format: "%08d", frac)
        while fracText.last == "0" { fracText.removeLast() }
        return "\(sign)\(whole).\(fracText)"
    }

    public static func estimateSize(inputCount: Int, outputCount: Int) -> Int {
        CoinSelection.estimateSize(inputCount: inputCount, outputCount: outputCount)
    }

    public static func feeForSize(_ sizeBytes: Int) throws -> Int64 {
        guard sizeBytes >= 0 else { throw WalletError.invalidAmount }
        let rated = try multiply(Int64(sizeBytes), feeKoinuPerByte)
        return max(minTxFeeKoinu, rated)
    }

    public static func estimateFee(inputCount: Int, outputCount: Int) throws -> Int64 {
        try feeForSize(estimateSize(inputCount: inputCount, outputCount: outputCount))
    }

    public static func requireFeeWithinCap(_ feeKoinu: Int64) throws {
        guard feeKoinu >= 0, feeKoinu <= maxTxFeeKoinu else { throw WalletError.feeTooHigh }
    }

    public static func requireMoneyRange(_ koinu: Int64) throws {
        guard koinu >= 0, koinu <= maxMoneyKoinu else { throw WalletError.invalidAmount }
    }

    public static func add(_ lhs: Int64, _ rhs: Int64) throws -> Int64 {
        let (value, overflow) = lhs.addingReportingOverflow(rhs)
        guard !overflow else { throw WalletError.invalidAmount }
        return value
    }

    public static func subtract(_ lhs: Int64, _ rhs: Int64) throws -> Int64 {
        let (value, overflow) = lhs.subtractingReportingOverflow(rhs)
        guard !overflow else { throw WalletError.invalidAmount }
        return value
    }

    public static func multiply(_ lhs: Int64, _ rhs: Int64) throws -> Int64 {
        let (value, overflow) = lhs.multipliedReportingOverflow(by: rhs)
        guard !overflow else { throw WalletError.invalidAmount }
        return value
    }

    public static func isHighFee(feeKoinu: Int64, sizeBytes: Int) -> Bool {
        if feeKoinu >= highTxFeeKoinu { return true }
        guard sizeBytes > 0 else { return feeKoinu > 0 }
        guard let scaled = try? multiply(feeKoinu, 1_000) else { return true }
        let feePerKb = scaled / Int64(sizeBytes)
        return feePerKb > highTxFeePerKb
    }
}
