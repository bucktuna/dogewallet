import Foundation

public struct HDKey: Equatable {
    public var privateKey: Data
    public var chainCode: Data
}

public enum Bip32 {
    public static let hardened: UInt32 = 0x8000_0000
    private static let n = integer(fromHex: "FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141")

    public static func masterKey(seed: Data) throws -> HDKey {
        var I = Hashes.hmacSHA512(key: Data("Bitcoin seed".utf8), data: seed)
        defer { I.wipe() }
        var key = Data(I.prefix(32))
        var chain = Data(I.suffix(32))
        let k = integer(from: key)
        guard k > BigUInt.zero, k < n else {
            key.wipe()
            chain.wipe()
            throw WalletError.signingFailed
        }
        return HDKey(privateKey: key, chainCode: chain)
    }

    public static func derivePath(seed: Data, path: String) throws -> HDKey {
        guard path.hasPrefix("m/") else { throw WalletError.signingFailed }
        var node = try masterKey(seed: seed)
        var succeeded = false
        defer {
            if !succeeded { node.wipe() }
        }
        for part in path.dropFirst(2).split(separator: "/") {
            let hardenedFlag = part.hasSuffix("'") || part.hasSuffix("h") || part.hasSuffix("H")
            let trimmed = part.trimmingCharacters(in: CharacterSet(charactersIn: "'hH"))
            guard let index = UInt32(trimmed) else { throw WalletError.signingFailed }
            if !hardenedFlag {
                guard index < hardened else { throw WalletError.invalidDerivationIndex }
            }
            let next = try ckdPriv(parent: node, index: hardenedFlag ? (index | hardened) : index)
            node.wipe()
            node = next
        }
        succeeded = true
        return node
    }

    public static func ckdPriv(parent: HDKey, index: UInt32) throws -> HDKey {
        var data = Data()
        defer { data.wipe() }
        if index & hardened != 0 {
            data.append(0)
            data.append(parent.privateKey)
        } else {
            data.append(try Secp256k1.publicKeyCompressed(parent.privateKey))
        }
        data.append(UInt8((index >> 24) & 0xff))
        data.append(UInt8((index >> 16) & 0xff))
        data.append(UInt8((index >> 8) & 0xff))
        data.append(UInt8(index & 0xff))
        var I = Hashes.hmacSHA512(key: parent.chainCode, data: data)
        defer { I.wipe() }
        let il = integer(from: Data(I.prefix(32)))
        guard il < n else { throw WalletError.signingFailed }
        let child = (il + integer(from: parent.privateKey)).modulo(n)
        guard child != .zero else { throw WalletError.signingFailed }
        return HDKey(privateKey: child.data32(), chainCode: Data(I.suffix(32)))
    }

    private static func integer(from data: Data) -> BigUInt {
        BigUInt(data)
    }

    private static func integer(fromHex hex: String) -> BigUInt {
        BigUInt(hex: hex)
    }
}

/// Minimal big-endian unsigned integer for BIP32 modular arithmetic.
struct BigUInt: Equatable, Comparable {
    private var limbs: [UInt32] // little-endian 32-bit limbs

    static let zero = BigUInt(limbs: [0])

    init(_ data: Data) {
        var limbs: [UInt32] = []
        var bytes = Array(data)
        while bytes.count % 4 != 0 { bytes.insert(0, at: 0) }
        var i = bytes.count
        while i > 0 {
            i -= 4
            let value = (UInt32(bytes[i]) << 24) | (UInt32(bytes[i + 1]) << 16) | (UInt32(bytes[i + 2]) << 8) | UInt32(bytes[i + 3])
            limbs.append(value)
        }
        self.limbs = limbs.isEmpty ? [0] : limbs
        normalize()
    }

    init(hex: String) {
        var clean = hex
        if clean.count % 2 != 0 { clean = "0" + clean }
        self.init(try! Hex.decode(clean))
    }

    private init(limbs: [UInt32]) {
        self.limbs = limbs
        normalize()
    }

    private mutating func normalize() {
        while limbs.count > 1 && limbs.last == 0 { limbs.removeLast() }
    }

    static func < (lhs: BigUInt, rhs: BigUInt) -> Bool {
        if lhs.limbs.count != rhs.limbs.count { return lhs.limbs.count < rhs.limbs.count }
        for i in stride(from: lhs.limbs.count - 1, through: 0, by: -1) {
            if lhs.limbs[i] != rhs.limbs[i] { return lhs.limbs[i] < rhs.limbs[i] }
        }
        return false
    }

    static func + (lhs: BigUInt, rhs: BigUInt) -> BigUInt {
        let count = max(lhs.limbs.count, rhs.limbs.count)
        var out = [UInt32](repeating: 0, count: count + 1)
        var carry: UInt64 = 0
        for i in 0..<count {
            let a = i < lhs.limbs.count ? UInt64(lhs.limbs[i]) : 0
            let b = i < rhs.limbs.count ? UInt64(rhs.limbs[i]) : 0
            let sum = a + b + carry
            out[i] = UInt32(sum & 0xffff_ffff)
            carry = sum >> 32
        }
        out[count] = UInt32(carry)
        return BigUInt(limbs: out)
    }

    func modulo(_ mod: BigUInt) -> BigUInt {
        if self < mod { return self }
        // secp256k1 order is just below 2^256, so subtract while needed after add of two 256-bit values.
        var value = self
        while !(value < mod) {
            value = value.subtracting(mod)
        }
        return value
    }

    private func subtracting(_ other: BigUInt) -> BigUInt {
        var out = limbs
        var borrow: Int64 = 0
        for i in 0..<out.count {
            let b = i < other.limbs.count ? Int64(other.limbs[i]) : 0
            var diff = Int64(out[i]) - b - borrow
            if diff < 0 {
                diff += 1 << 32
                borrow = 1
            } else {
                borrow = 0
            }
            out[i] = UInt32(diff)
        }
        return BigUInt(limbs: out)
    }

    func data32() -> Data {
        var out = Data(count: 32)
        for i in 0..<limbs.count {
            let limb = limbs[i]
            let offset = 32 - (i + 1) * 4
            if offset >= 0 {
                out[offset] = UInt8((limb >> 24) & 0xff)
                out[offset + 1] = UInt8((limb >> 16) & 0xff)
                out[offset + 2] = UInt8((limb >> 8) & 0xff)
                out[offset + 3] = UInt8(limb & 0xff)
            }
        }
        return out
    }
}
