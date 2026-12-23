package app.dogewallet.core

import org.bouncycastle.asn1.ASN1Integer
import org.bouncycastle.asn1.DERSequenceGenerator
import org.bouncycastle.asn1.sec.SECNamedCurves
import org.bouncycastle.crypto.digests.SHA256Digest
import org.bouncycastle.crypto.params.ECDomainParameters
import org.bouncycastle.crypto.params.ECPrivateKeyParameters
import org.bouncycastle.crypto.params.ECPublicKeyParameters
import org.bouncycastle.crypto.signers.ECDSASigner
import org.bouncycastle.crypto.signers.HMacDSAKCalculator
import org.bouncycastle.math.ec.ECPoint
import java.io.ByteArrayOutputStream
import java.math.BigInteger

object Secp256k1 {
    private val curve = SECNamedCurves.getByName("secp256k1")
    val domain = ECDomainParameters(curve.curve, curve.g, curve.n, curve.h)
    private val halfN: BigInteger = curve.n.shiftRight(1)

    fun publicKeyCompressed(privateKey: ByteArray): ByteArray {
        val d = BigInteger(1, privateKey)
        require(d > BigInteger.ZERO && d < curve.n) { "invalid private key" }
        val point = curve.g.multiply(d).normalize()
        return point.getEncoded(true)
    }

    /**
     * RFC6979 deterministic ECDSA over a 32-byte digest, canonical low-S DER.
     */
    fun signDigest(privateKey: ByteArray, digest: ByteArray): ByteArray {
        require(privateKey.size == 32) { "private key must be 32 bytes" }
        require(digest.size == 32) { "digest must be 32 bytes" }
        val d = BigInteger(1, privateKey)
        require(d > BigInteger.ZERO && d < curve.n) { "invalid private key" }
        val signer = ECDSASigner(HMacDSAKCalculator(SHA256Digest()))
        signer.init(true, ECPrivateKeyParameters(d, domain))
        val rs = signer.generateSignature(digest)
        val r = rs[0]
        var s = rs[1]
        if (s > halfN) {
            s = curve.n.subtract(s)
        }
        return derEncode(r, s)
    }

    fun verifyDigest(publicKeyCompressed: ByteArray, digest: ByteArray, derSignature: ByteArray): Boolean {
        if (digest.size != 32) return false
        return try {
            val point: ECPoint = curve.curve.decodePoint(publicKeyCompressed)
            val (r, s) = derDecode(derSignature)
            if (s > halfN) return false
            val signer = ECDSASigner()
            signer.init(false, ECPublicKeyParameters(point, domain))
            signer.verifySignature(digest, r, s)
        } catch (_: Exception) {
            false
        }
    }

    fun derEncode(r: BigInteger, s: BigInteger): ByteArray {
        val out = ByteArrayOutputStream()
        val seq = DERSequenceGenerator(out)
        seq.addObject(ASN1Integer(r))
        seq.addObject(ASN1Integer(s))
        seq.close()
        return out.toByteArray()
    }

    private fun derDecode(der: ByteArray): Pair<BigInteger, BigInteger> {
        val seq = org.bouncycastle.asn1.ASN1Sequence.getInstance(der)
        val r = ASN1Integer.getInstance(seq.getObjectAt(0)).positiveValue
        val s = ASN1Integer.getInstance(seq.getObjectAt(1)).positiveValue
        return r to s
    }
}
