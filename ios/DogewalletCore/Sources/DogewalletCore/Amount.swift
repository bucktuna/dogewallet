import Foundation

public enum Amount {
    public static let koinuPerDoge: Int64 = 100_000_000
    public static let dustKoinu: Int64 = 1_000_000
    public static let hardDustKoinu: Int64 = 100_000
    public static let feeKoinuPerByte: Int64 = 1_000

    public static func parseDoge(_ input: String) throws -> Int64 {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw WalletError.invalidAmount }
        let pattern = #"^\d+(\.\d{1,8})?$"#
        guard text.range(of: pattern, options: .regularExpression) != nil else {
            throw WalletError.invalidAmount
        }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard let whole = Int64(parts[0]) else { throw WalletError.invalidAmount }
        var frac = "00000000"
        if parts.count == 2 {
            frac = parts[1] + String(repeating: "0", count: 8 - parts[1].count)
        }
        guard let fracValue = Int64(frac) else { throw WalletError.invalidAmount }
        let (scaled, overflow1) = whole.multipliedReportingOverflow(by: koinuPerDoge)
        let (total, overflow2) = scaled.addingReportingOverflow(fracValue)
        guard !overflow1, !overflow2, total >= 0 else { throw WalletError.invalidAmount }
        return total
    }

    public static func formatDoge(_ koinu: Int64) -> String {
        let sign = koinu < 0 ? "-" : ""
        let absValue = koinu == Int64.min ? Int64.max : abs(koinu)
        let whole = absValue / koinuPerDoge
        let frac = absValue % koinuPerDoge
        if frac == 0 { return "\(sign)\(whole)" }
        var fracText = String(format: "%08d", frac)
        while fracText.last == "0" { fracText.removeLast() }
        return "\(sign)\(whole).\(fracText)"
    }

    public static func estimateFee(inputCount: Int, outputCount: Int) -> Int64 {
        let size = 10 + (148 * inputCount) + (34 * outputCount)
        return Int64(size) * feeKoinuPerByte
    }
}
