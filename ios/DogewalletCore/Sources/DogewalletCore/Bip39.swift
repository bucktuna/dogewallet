import Foundation
#if canImport(Security)
import Security
#endif

public enum Bip39 {
    private static let allowedWordCounts: Set<Int> = [12, 15, 18, 21, 24]

    private static let wordlist: [String] = {
        guard let url = Bundle.module.url(forResource: "bip39-english", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            fatalError("missing BIP39 English wordlist")
        }
        let words = text.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.isEmpty }
        precondition(words.count == 2048)
        return words
    }()

    private static let indexByWord: [String: Int] = {
        Dictionary(uniqueKeysWithValues: wordlist.enumerated().map { ($0.element, $0.offset) })
    }()

    public static func generateMnemonic() throws -> String {
        var entropy = Data(count: 16)
        #if canImport(Security)
        let status = entropy.withUnsafeMutableBytes { ptr in
            SecRandomCopyBytes(kSecRandomDefault, 16, ptr.baseAddress!)
        }
        guard status == errSecSuccess else { throw WalletError.invalidMnemonic }
        #else
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: "/dev/urandom"))
        defer { try? handle.close() }
        guard let bytes = try handle.read(upToCount: 16), bytes.count == 16 else {
            throw WalletError.invalidMnemonic
        }
        entropy = bytes
        #endif
        return try entropyToMnemonic(entropy)
    }

    public static func entropyToMnemonic(_ entropy: Data) throws -> String {
        guard entropy.count == 16 else { throw WalletError.invalidMnemonic }
        let checksum = Hashes.sha256(entropy)[0] >> 4
        var bits = 0
        var bitCount = 0
        var words: [String] = []
        func push(_ value: Int, _ count: Int) {
            bits = (bits << count) | value
            bitCount += count
            while bitCount >= 11 {
                bitCount -= 11
                let index = (bits >> bitCount) & 0x7ff
                words.append(wordlist[index])
            }
        }
        for byte in entropy { push(Int(byte), 8) }
        push(Int(checksum), 4)
        return words.joined(separator: " ")
    }

    public static func normalize(_ mnemonic: String) -> String {
        mnemonic
            .decomposedStringWithCompatibilityMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    public static func validate(_ mnemonic: String) -> Bool {
        guard isSafeMnemonicInput(mnemonic) else { return false }
        return (try? mnemonicToEntropy(normalize(mnemonic))) != nil
    }

    public static func mnemonicToEntropy(_ mnemonic: String) throws -> Data {
        guard isSafeMnemonicInput(mnemonic) else { throw WalletError.invalidMnemonic }
        let words = normalize(mnemonic).split(separator: " ").map(String.init)
        guard allowedWordCounts.contains(words.count) else { throw WalletError.invalidMnemonic }
        let checksumBits = words.count / 3
        let entropyBytes = (words.count * 11 - checksumBits) / 8
        var bits = 0
        var bitCount = 0
        var entropy = Data()
        for word in words {
            guard let index = indexByWord[word] else { throw WalletError.invalidMnemonic }
            bits = (bits << 11) | index
            bitCount += 11
            while bitCount >= 8 && entropy.count < entropyBytes {
                bitCount -= 8
                entropy.append(UInt8((bits >> bitCount) & 0xff))
            }
        }
        guard entropy.count == entropyBytes, bitCount == checksumBits else { throw WalletError.invalidMnemonic }
        let checksum = bits & ((1 << checksumBits) - 1)
        let expected = Int(Hashes.sha256(entropy)[0]) >> (8 - checksumBits)
        guard checksum == expected else { throw WalletError.invalidMnemonic }
        return entropy
    }

    public static func mnemonicToSeed(_ mnemonic: String, passphrase: String = "") throws -> Data {
        guard isSafeMnemonicInput(mnemonic) else { throw WalletError.invalidMnemonic }
        let normalized = normalize(mnemonic).decomposedStringWithCompatibilityMapping
        _ = try mnemonicToEntropy(normalized)
        let password = Data(normalized.utf8)
        let normalizedPassphrase = passphrase.decomposedStringWithCompatibilityMapping
        let salt = Data(("mnemonic" + normalizedPassphrase).utf8)
        return Hashes.pbkdf2HMACSHA512(password: password, salt: salt, iterations: 2048, dkLen: 64)
    }

    private static func isSafeMnemonicInput(_ mnemonic: String) -> Bool {
        guard mnemonic.count <= 2048 else { return false }
        for scalar in mnemonic.unicodeScalars {
            let value = scalar.value
            if value == 0x7F { return false }
            if value < 0x20 && value != 0x09 && value != 0x0A && value != 0x0D {
                return false
            }
        }
        return true
    }
}
