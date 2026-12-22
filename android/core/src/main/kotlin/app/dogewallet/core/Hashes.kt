package app.dogewallet.core

import org.bouncycastle.crypto.digests.RIPEMD160Digest
import java.security.MessageDigest
import javax.crypto.Mac
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

object Hashes {
    fun sha256(data: ByteArray): ByteArray =
        MessageDigest.getInstance("SHA-256").digest(data)

    fun hash256(data: ByteArray): ByteArray = sha256(sha256(data))

    fun ripemd160(data: ByteArray): ByteArray {
        val digest = RIPEMD160Digest()
        digest.update(data, 0, data.size)
        val out = ByteArray(digest.digestSize)
        digest.doFinal(out, 0)
        return out
    }

    fun hash160(data: ByteArray): ByteArray = ripemd160(sha256(data))

    fun hmacSha512(key: ByteArray, data: ByteArray): ByteArray {
        val mac = Mac.getInstance("HmacSHA512")
        mac.init(SecretKeySpec(key, "HmacSHA512"))
        return mac.doFinal(data)
    }

    fun pbkdf2HmacSha512(password: CharArray, salt: ByteArray, iterations: Int, dkLen: Int): ByteArray {
        val spec = PBEKeySpec(password, salt, iterations, dkLen * 8)
        val factory = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA512")
        return factory.generateSecret(spec).encoded
    }
}
