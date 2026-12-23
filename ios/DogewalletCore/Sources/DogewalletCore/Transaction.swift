import Foundation

public struct UTXO: Equatable, Sendable {
    public var txid: String
    public var vout: Int
    public var valueKoinu: Int64
    public var scriptPubKeyHex: String?

    public init(txid: String, vout: Int, valueKoinu: Int64, scriptPubKeyHex: String? = nil) {
        self.txid = txid
        self.vout = vout
        self.valueKoinu = valueKoinu
        self.scriptPubKeyHex = scriptPubKeyHex
    }
}

public struct TxOutput: Equatable {
    public var valueKoinu: Int64
    public var scriptPubKey: Data
}

public struct UnsignedInput: Equatable {
    public var txid: String
    public var vout: Int
    public var valueKoinu: Int64
    public var scriptPubKey: Data
}

public struct SignedTransaction: Equatable {
    public var rawHex: String
    public var txid: String
    public var feeKoinu: Int64
    public var sizeBytes: Int
}

public enum DogecoinTransaction {
    public static let sighashAll: UInt8 = 0x01

    public static func buildAndSign(
        inputs: [UnsignedInput],
        outputs: [TxOutput],
        privateKey: Data,
        publicKeyCompressed: Data
    ) throws -> SignedTransaction {
        try requireNonEmpty(inputs: inputs, outputs: outputs)
        try requireUniqueInputs(inputs)
        try validateMoney(inputs: inputs, outputs: outputs)
        var scriptSigs: [Data] = []
        for (index, _) in inputs.enumerated() {
            let sighash = try signatureHash(inputs: inputs, outputs: outputs, inputIndex: index)
            let der = try Secp256k1.signDigest(privateKey: privateKey, digest: sighash)
            guard Secp256k1.verifyDigest(publicKeyCompressed: publicKeyCompressed, digest: sighash, derSignature: der) else {
                throw WalletError.signingFailed
            }
            scriptSigs.append(scriptSig(derSignature: der, publicKeyCompressed: publicKeyCompressed))
        }
        let raw = try serialize(inputs: inputs, outputs: outputs, scriptSigs: scriptSigs)
        let txid = Hex.encode(Data(Hashes.hash256(raw).reversed()))
        var totalIn: Int64 = 0
        for input in inputs {
            totalIn = try Amount.add(totalIn, input.valueKoinu)
            try Amount.requireMoneyRange(totalIn)
        }
        var totalOut: Int64 = 0
        for output in outputs {
            totalOut = try Amount.add(totalOut, output.valueKoinu)
            try Amount.requireMoneyRange(totalOut)
        }
        let fee = try Amount.subtract(totalIn, totalOut)
        try Amount.requireFeeWithinCap(fee)
        return SignedTransaction(rawHex: Hex.encode(raw), txid: txid, feeKoinu: fee, sizeBytes: raw.count)
    }

    public static func signatureHash(inputs: [UnsignedInput], outputs: [TxOutput], inputIndex: Int) throws -> Data {
        try requireNonEmpty(inputs: inputs, outputs: outputs)
        try validateMoney(inputs: inputs, outputs: outputs)
        var preimage = Data()
        appendInt32(&preimage, 1)
        appendVarInt(&preimage, UInt64(inputs.count))
        for (i, input) in inputs.enumerated() {
            try Outpoint.validate(txid: input.txid, vout: input.vout)
            preimage.append(try Data(Hex.decode(input.txid).reversed()))
            appendInt32(&preimage, try Outpoint.uint32Vout(input.vout))
            if i == inputIndex {
                appendVarInt(&preimage, UInt64(input.scriptPubKey.count))
                preimage.append(input.scriptPubKey)
            } else {
                appendVarInt(&preimage, 0)
            }
            appendInt32(&preimage, 0xffff_ffff)
        }
        appendVarInt(&preimage, UInt64(outputs.count))
        for output in outputs {
            try Amount.requireMoneyRange(output.valueKoinu)
            appendInt64(&preimage, UInt64(bitPattern: output.valueKoinu))
            appendVarInt(&preimage, UInt64(output.scriptPubKey.count))
            preimage.append(output.scriptPubKey)
        }
        appendInt32(&preimage, 0)
        appendInt32(&preimage, 1)
        return Hashes.hash256(preimage)
    }

    public static func requireUniqueInputs(_ inputs: [UnsignedInput]) throws {
        var seen = Set<String>()
        for input in inputs {
            try Outpoint.validate(txid: input.txid, vout: input.vout)
            try Amount.requireMoneyRange(input.valueKoinu)
            let key = "\(input.txid.lowercased()):\(input.vout)"
            guard seen.insert(key).inserted else { throw WalletError.duplicateOutpoint }
        }
    }

    public static func validateMoney(inputs: [UnsignedInput], outputs: [TxOutput]) throws {
        for input in inputs {
            try Amount.requireMoneyRange(input.valueKoinu)
        }
        for output in outputs {
            guard output.valueKoinu > 0 else { throw WalletError.invalidAmount }
            guard !output.scriptPubKey.isEmpty else { throw WalletError.signingFailed }
            try Amount.requireMoneyRange(output.valueKoinu)
        }
    }

    public static func serialize(inputs: [UnsignedInput], outputs: [TxOutput], scriptSigs: [Data]) throws -> Data {
        try requireNonEmpty(inputs: inputs, outputs: outputs)
        try validateMoney(inputs: inputs, outputs: outputs)
        try requireUniqueInputs(inputs)
        var out = Data()
        appendInt32(&out, 1)
        appendVarInt(&out, UInt64(inputs.count))
        for (i, input) in inputs.enumerated() {
            try Outpoint.validate(txid: input.txid, vout: input.vout)
            out.append(try Data(Hex.decode(input.txid).reversed()))
            appendInt32(&out, try Outpoint.uint32Vout(input.vout))
            appendVarInt(&out, UInt64(scriptSigs[i].count))
            out.append(scriptSigs[i])
            appendInt32(&out, 0xffff_ffff)
        }
        appendVarInt(&out, UInt64(outputs.count))
        for output in outputs {
            try Amount.requireMoneyRange(output.valueKoinu)
            appendInt64(&out, UInt64(bitPattern: output.valueKoinu))
            appendVarInt(&out, UInt64(output.scriptPubKey.count))
            out.append(output.scriptPubKey)
        }
        appendInt32(&out, 0)
        return out
    }

    public static func scriptSig(derSignature: Data, publicKeyCompressed: Data) -> Data {
        var sig = derSignature
        sig.append(sighashAll)
        var out = Data()
        writePushData(&out, sig)
        writePushData(&out, publicKeyCompressed)
        return out
    }

    /// Canonical Bitcoin/Dogecoin Script push of `bytes`.
    public static func writePushData(_ data: inout Data, _ bytes: Data) {
        let count = bytes.count
        if count == 0 {
            data.append(0x00)
        } else if count <= 75 {
            data.append(UInt8(count))
            data.append(bytes)
        } else if count <= 255 {
            data.append(0x4c)
            data.append(UInt8(count))
            data.append(bytes)
        } else if count <= 65_535 {
            data.append(0x4d)
            data.append(UInt8(count & 0xff))
            data.append(UInt8((count >> 8) & 0xff))
            data.append(bytes)
        } else {
            data.append(0x4e)
            appendInt32(&data, UInt32(count))
            data.append(bytes)
        }
    }

    private static func requireNonEmpty(inputs: [UnsignedInput], outputs: [TxOutput]) throws {
        guard !inputs.isEmpty, !outputs.isEmpty else { throw WalletError.signingFailed }
    }

    static func appendVarInt(_ data: inout Data, _ value: UInt64) {
        if value < 0xfd {
            data.append(UInt8(value))
        } else if value <= 0xffff {
            data.append(0xfd)
            data.append(UInt8(value & 0xff))
            data.append(UInt8((value >> 8) & 0xff))
        } else if value <= 0xffff_ffff {
            data.append(0xfe)
            appendInt32(&data, UInt32(value))
        } else {
            data.append(0xff)
            appendInt64(&data, value)
        }
    }

    static func appendInt32(_ data: inout Data, _ value: UInt32) {
        data.append(UInt8(value & 0xff))
        data.append(UInt8((value >> 8) & 0xff))
        data.append(UInt8((value >> 16) & 0xff))
        data.append(UInt8((value >> 24) & 0xff))
    }

    static func appendInt64(_ data: inout Data, _ value: UInt64) {
        for i in 0..<8 {
            data.append(UInt8((value >> (8 * i)) & 0xff))
        }
    }
}
