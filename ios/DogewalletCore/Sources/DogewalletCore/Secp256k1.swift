import Foundation
import CSecp256k1

public enum Secp256k1 {
    private static let context: OpaquePointer = {
        guard let ctx = secp256k1_context_create(UInt32(SECP256K1_CONTEXT_NONE)) else {
            fatalError("secp256k1 context")
        }
        var seed = [UInt8](repeating: 0, count: 32)
        _ = seed.withUnsafeMutableBytes { ptr in
            secp256k1_context_randomize(ctx, ptr.bindMemory(to: UInt8.self).baseAddress)
        }
        return ctx
    }()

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
        var pubkey = secp256k1_pubkey()
        let parsed = publicKeyCompressed.withUnsafeBytes { ptr in
            secp256k1_ec_pubkey_parse(
                context,
                &pubkey,
                ptr.bindMemory(to: UInt8.self).baseAddress!,
                publicKeyCompressed.count
            )
        }
        guard parsed == 1 else { return false }
        var signature = secp256k1_ecdsa_signature()
        let parsedSig = derSignature.withUnsafeBytes { ptr in
            secp256k1_ecdsa_signature_parse_der(
                context,
                &signature,
                ptr.bindMemory(to: UInt8.self).baseAddress!,
                derSignature.count
            )
        }
        guard parsedSig == 1 else { return false }
        var normalized = secp256k1_ecdsa_signature()
        _ = secp256k1_ecdsa_signature_normalize(context, &normalized, &signature)
        let ok = digest.withUnsafeBytes { ptr in
            secp256k1_ecdsa_verify(
                context,
                &normalized,
                ptr.bindMemory(to: UInt8.self).baseAddress!,
                &pubkey
            )
        }
        return ok == 1
    }
}
