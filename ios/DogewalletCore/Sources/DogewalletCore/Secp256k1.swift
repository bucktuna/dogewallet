import Foundation
import CSecp256k1
#if canImport(Security)
import Security
#endif
#if canImport(Darwin)
import Darwin
#endif

public enum Secp256k1 {
    private static let context: OpaquePointer = {
        guard let ctx = secp256k1_context_create(UInt32(SECP256K1_CONTEXT_NONE)) else {
            fatalError("secp256k1 context")
        }
        var seed = randomBlindingSeed()
        let randomized = seed.withUnsafeMutableBytes { ptr in
            secp256k1_context_randomize(ctx, ptr.bindMemory(to: UInt8.self).baseAddress)
        }
        zeroSeed(&seed)
        precondition(randomized == 1, "secp256k1_context_randomize failed")
        return ctx
    }()

    /// 32-byte OS CSPRNG seed used for libsecp256k1 context blinding.
    static func randomBlindingSeed() -> [UInt8] {
        var seed = [UInt8](repeating: 0, count: 32)
        #if canImport(Security)
        let status = seed.withUnsafeMutableBytes { ptr in
            SecRandomCopyBytes(kSecRandomDefault, 32, ptr.baseAddress!)
        }
        precondition(status == errSecSuccess, "SecRandomCopyBytes failed")
        #else
        fillFromUrandom(&seed)
        #endif
        return seed
    }

    static func zeroSeed(_ seed: inout [UInt8]) {
        seed.withUnsafeMutableBytes { ptr in
            guard let base = ptr.baseAddress else { return }
            #if canImport(Darwin)
            _ = memset_s(base, ptr.count, 0, ptr.count)
            #else
            volatileZero(base, count: ptr.count)
            #endif
        }
    }

    public static func publicKeyCompressed(_ privateKey: Data) throws -> Data {
        guard privateKey.count == 32 else { throw WalletError.signingFailed }
        var pubkey = secp256k1_pubkey()
        let created = privateKey.withUnsafeBytes { ptr in
            secp256k1_ec_pubkey_create(context, &pubkey, ptr.bindMemory(to: UInt8.self).baseAddress!)
        }
        guard created == 1 else { throw WalletError.signingFailed }
        var output = [UInt8](repeating: 0, count: 33)
        var length = 33
        let serialized = output.withUnsafeMutableBytes { outPtr in
            secp256k1_ec_pubkey_serialize(
                context,
                outPtr.bindMemory(to: UInt8.self).baseAddress!,
                &length,
                &pubkey,
                UInt32(SECP256K1_EC_COMPRESSED)
            )
        }
        guard serialized == 1, length == 33 else { throw WalletError.signingFailed }
        return Data(output)
    }

    /// RFC6979 deterministic ECDSA, canonical low-S DER.
    public static func signDigest(privateKey: Data, digest: Data) throws -> Data {
        guard privateKey.count == 32, digest.count == 32 else { throw WalletError.signingFailed }
        var signature = secp256k1_ecdsa_signature()
        let signed = digest.withUnsafeBytes { msgPtr in
            privateKey.withUnsafeBytes { keyPtr in
                secp256k1_ecdsa_sign(
                    context,
                    &signature,
                    msgPtr.bindMemory(to: UInt8.self).baseAddress!,
                    keyPtr.bindMemory(to: UInt8.self).baseAddress!,
                    nil,
                    nil
                )
            }
        }
        guard signed == 1 else { throw WalletError.signingFailed }
        var normalized = secp256k1_ecdsa_signature()
        _ = secp256k1_ecdsa_signature_normalize(context, &normalized, &signature)
        var der = [UInt8](repeating: 0, count: 72)
        var derLen = 72
        let serialized = der.withUnsafeMutableBytes { ptr in
            secp256k1_ecdsa_signature_serialize_der(
                context,
                ptr.bindMemory(to: UInt8.self).baseAddress!,
                &derLen,
                &normalized
            )
        }
        guard serialized == 1 else { throw WalletError.signingFailed }
        return Data(der.prefix(derLen))
    }

    public static func verifyDigest(publicKeyCompressed: Data, digest: Data, derSignature: Data) -> Bool {
        guard digest.count == 32, publicKeyCompressed.count == 33, !derSignature.isEmpty else { return false }
        var pubkey = secp256k1_pubkey()
        let parsed = publicKeyCompressed.withUnsafeBytes { ptr -> Int32 in
            guard let base = ptr.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return secp256k1_ec_pubkey_parse(context, &pubkey, base, publicKeyCompressed.count)
        }
        guard parsed == 1 else { return false }
        var signature = secp256k1_ecdsa_signature()
        let parsedSig = derSignature.withUnsafeBytes { ptr -> Int32 in
            guard let base = ptr.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return secp256k1_ecdsa_signature_parse_der(context, &signature, base, derSignature.count)
        }
        guard parsedSig == 1 else { return false }
        var normalized = secp256k1_ecdsa_signature()
        let highS = secp256k1_ecdsa_signature_normalize(context, &normalized, &signature)
        guard highS == 0 else { return false }
        let ok = digest.withUnsafeBytes { ptr -> Int32 in
            guard let base = ptr.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return secp256k1_ecdsa_verify(context, &signature, base, &pubkey)
        }
        return ok == 1
    }

    #if !canImport(Security)
    private static func fillFromUrandom(_ seed: inout [UInt8]) {
        guard let handle = FileHandle(forReadingAtPath: "/dev/urandom") else {
            fatalError("CSPRNG unavailable")
        }
        defer { try? handle.close() }
        guard let bytes = try? handle.read(upToCount: 32), bytes.count == 32 else {
            fatalError("CSPRNG read failed")
        }
        seed = Array(bytes)
    }
    #endif

    #if !canImport(Darwin)
    private static func volatileZero(_ base: UnsafeMutableRawPointer, count: Int) {
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        for index in 0..<count {
            bytes.advanced(by: index).pointee = 0
        }
        var sink: UInt8 = 0
        for index in 0..<count {
            sink |= bytes.advanced(by: index).pointee
        }
        precondition(sink == 0)
    }
    #endif
}
