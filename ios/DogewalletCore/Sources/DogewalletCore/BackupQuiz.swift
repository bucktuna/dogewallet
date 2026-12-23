import Foundation
#if canImport(Security)
import Security
#endif

public enum BackupQuiz {
    public static let wordCount = 12
    public static let questionCount = 3

    public static func positions() -> [Int] {
        var pool = Array(1...wordCount)
        for index in stride(from: pool.count - 1, through: 1, by: -1) {
            let swapIndex = randomIndex(upperBound: index + 1)
            pool.swapAt(index, swapIndex)
        }
        return Array(pool.prefix(questionCount)).sorted()
    }

    public static func verify(mnemonic: String, positions: [Int], answers: [String]) -> Bool {
        let words = mnemonic
            .split(whereSeparator: \.isWhitespace)
            .map { $0.lowercased() }
        guard words.count == wordCount,
              positions.count == questionCount,
              answers.count == positions.count,
              Set(positions).count == positions.count
        else { return false }

        for (position, answer) in zip(positions, answers) {
            guard (1...wordCount).contains(position) else { return false }
            let normalized = answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalized.isEmpty, normalized == words[position - 1] else { return false }
        }
        return true
    }

    private static func randomIndex(upperBound: Int) -> Int {
        precondition(upperBound > 0)
        let limit = UInt32(upperBound)
        let maxUnbiased = UInt32.max - (UInt32.max % limit)
        while true {
            let value = randomUInt32()
            if value < maxUnbiased {
                return Int(value % limit)
            }
        }
    }

    private static func randomUInt32() -> UInt32 {
        var value: UInt32 = 0
        #if canImport(Security)
        let status = withUnsafeMutableBytes(of: &value) { ptr in
            SecRandomCopyBytes(kSecRandomDefault, MemoryLayout<UInt32>.size, ptr.baseAddress!)
        }
        precondition(status == errSecSuccess, "SecRandomCopyBytes failed")
        #else
        guard let handle = try? FileHandle(forReadingFrom: URL(fileURLWithPath: "/dev/urandom")) else {
            fatalError("CSPRNG unavailable")
        }
        defer { try? handle.close() }
        guard let bytes = try? handle.read(upToCount: MemoryLayout<UInt32>.size),
              bytes.count == MemoryLayout<UInt32>.size
        else {
            fatalError("CSPRNG read failed")
        }
        value = bytes.withUnsafeBytes { $0.load(as: UInt32.self) }
        #endif
        return value
    }
}
