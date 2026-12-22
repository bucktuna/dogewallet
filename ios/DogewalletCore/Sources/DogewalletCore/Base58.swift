import Foundation

public enum Base58 {
    private static let alphabet = Array("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz")
    private static let index: [Int] = {
        var table = Array(repeating: -1, count: 128)
        for (i, ch) in alphabet.enumerated() {
            table[Int(ch.asciiValue!)] = i
        }
        return table
    }()

    public static func encode(_ data: Data) -> String {
        if data.isEmpty { return "" }
        var zeros = 0
        for byte in data {
            if byte == 0 { zeros += 1 } else { break }
        }
        var digits = [Int](repeating: 0, count: data.count * 138 / 100 + 1)
        var length = 0
        for byte in data {
            var carry = Int(byte)
            var i = 0
            var j = digits.count - 1
            while j >= 0 && (carry != 0 || i < length) {
                carry += 256 * digits[j]
                digits[j] = carry % 58
                carry /= 58
                i += 1
                j -= 1
            }
            length = i
        }
        var start = digits.count - length
        while start < digits.count && digits[start] == 0 { start += 1 }
        var result = String(repeating: "1", count: zeros)
        for i in start..<digits.count {
            result.append(alphabet[digits[i]])
        }
        return result
    }

    public static func decode(_ text: String) throws -> Data {
        guard !text.isEmpty else { throw WalletError.invalidAddress }
        var zeros = 0
        for ch in text {
            if ch == "1" { zeros += 1 } else { break }
        }
        var bytes = [UInt8](repeating: 0, count: text.count)
        var length = 0
        for ch in text {
            guard let ascii = ch.asciiValue, ascii < 128, index[Int(ascii)] >= 0 else {
                throw WalletError.invalidAddress
            }
            var carry = index[Int(ascii)]
            var i = 0
            var j = bytes.count - 1
            while j >= 0 && (carry != 0 || i < length) {
                carry += 58 * Int(bytes[j])
                bytes[j] = UInt8(carry % 256)
                carry /= 256
                i += 1
                j -= 1
            }
            length = i
        }
        var start = bytes.count - length
        while start < bytes.count && bytes[start] == 0 { start += 1 }
        return Data(repeating: 0, count: zeros) + Data(bytes[start...])
    }

    public static func encodeCheck(_ payload: Data) -> String {
        let checksum = Hashes.hash256(payload).prefix(4)
        return encode(payload + checksum)
    }

    public static func decodeCheck(_ text: String) throws -> Data {
        let raw = try decode(text)
        guard raw.count >= 4 else { throw WalletError.invalidAddress }
        let payload = raw.dropLast(4)
        let checksum = raw.suffix(4)
        let expected = Hashes.hash256(Data(payload)).prefix(4)
        guard Data(checksum) == Data(expected) else { throw WalletError.invalidAddress }
        return Data(payload)
    }
}
