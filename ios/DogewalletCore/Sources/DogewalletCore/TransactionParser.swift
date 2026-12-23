import Foundation

public struct ParsedTxInput: Equatable {
    public var txid: String
    public var vout: UInt32
    public var scriptSig: Data
    public var sequence: UInt32
}

public struct ParsedTransaction: Equatable {
    public var version: Int32
    public var inputs: [ParsedTxInput]
    public var outputs: [TxOutput]
    public var lockTime: UInt32
    public var txid: String
}

public enum TransactionParser {
    public static let maxScriptSize = 10_000

    public static func txid(rawHex: String) throws -> String {
        let raw = try decodeRaw(rawHex)
        return Hex.encode(Data(Hashes.hash256(raw).reversed()))
    }

    public static func parse(rawHex: String) throws -> ParsedTransaction {
        let raw = try decodeRaw(rawHex)
        return try parse(raw: raw)
    }

    public static func parse(raw: Data) throws -> ParsedTransaction {
        var reader = ByteReader(bytes: [UInt8](raw))
        let version = Int32(bitPattern: try reader.readUInt32())
        if reader.remaining > 0, reader.peek() == 0x00 {
            throw WalletError.invalidTransaction
        }
        let inputCount = try reader.readVarInt()
        guard inputCount >= 1, inputCount <= 100_000 else { throw WalletError.invalidTransaction }
        var inputs: [ParsedTxInput] = []
        inputs.reserveCapacity(Int(inputCount))
        for _ in 0..<inputCount {
            let prev = try reader.read(32)
            let vout = try reader.readUInt32()
            let scriptLen = try reader.readVarInt()
            guard scriptLen <= maxScriptSize else { throw WalletError.invalidTransaction }
            let scriptSig = Data(try reader.read(Int(scriptLen)))
            let sequence = try reader.readUInt32()
            inputs.append(
                ParsedTxInput(
                    txid: Hex.encode(Data(prev.reversed())),
                    vout: vout,
                    scriptSig: scriptSig,
                    sequence: sequence
                )
            )
        }
        let outputCount = try reader.readVarInt()
        guard outputCount >= 1, outputCount <= 100_000 else { throw WalletError.invalidTransaction }
        var outputs: [TxOutput] = []
        outputs.reserveCapacity(Int(outputCount))
        for _ in 0..<outputCount {
            let value = try reader.readInt64()
            guard value >= 0, value <= Amount.maxMoneyKoinu else { throw WalletError.invalidTransaction }
            let scriptLen = try reader.readVarInt()
            guard scriptLen <= maxScriptSize else { throw WalletError.invalidTransaction }
            let script = Data(try reader.read(Int(scriptLen)))
            outputs.append(TxOutput(valueKoinu: value, scriptPubKey: script))
        }
        let lockTime = try reader.readUInt32()
        guard reader.remaining == 0 else { throw WalletError.invalidTransaction }
        return ParsedTransaction(
            version: version,
            inputs: inputs,
            outputs: outputs,
            lockTime: lockTime,
            txid: Hex.encode(Data(Hashes.hash256(raw).reversed()))
        )
    }

    private static func decodeRaw(_ rawHex: String) throws -> Data {
        let trimmed = rawHex.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        guard !trimmed.isEmpty else { throw WalletError.invalidTransaction }
        do {
            return try Hex.decode(trimmed)
        } catch {
            throw WalletError.invalidTransaction
        }
    }
}

private struct ByteReader {
    let bytes: [UInt8]
    var offset = 0

    var remaining: Int { bytes.count - offset }

    func peek() -> UInt8 { bytes[offset] }

    mutating func read(_ count: Int) throws -> [UInt8] {
        guard count >= 0, offset + count <= bytes.count else { throw WalletError.invalidTransaction }
        let slice = Array(bytes[offset..<(offset + count)])
        offset += count
        return slice
    }

    mutating func readUInt8() throws -> UInt8 {
        try read(1)[0]
    }

    mutating func readUInt32() throws -> UInt32 {
        let b = try read(4)
        return UInt32(b[0]) | (UInt32(b[1]) << 8) | (UInt32(b[2]) << 16) | (UInt32(b[3]) << 24)
    }

    mutating func readInt64() throws -> Int64 {
        let b = try read(8)
        var value: UInt64 = 0
        for i in 0..<8 {
            value |= UInt64(b[i]) << (8 * i)
        }
        guard value <= UInt64(Int64.max) else { throw WalletError.invalidTransaction }
        return Int64(value)
    }

    mutating func readVarInt() throws -> UInt64 {
        let first = try readUInt8()
        switch first {
        case 0xfd:
            let b = try read(2)
            return UInt64(b[0]) | (UInt64(b[1]) << 8)
        case 0xfe:
            return UInt64(try readUInt32())
        case 0xff:
            let b = try read(8)
            var value: UInt64 = 0
            for i in 0..<8 {
                value |= UInt64(b[i]) << (8 * i)
            }
            return value
        default:
            return UInt64(first)
        }
    }
}
