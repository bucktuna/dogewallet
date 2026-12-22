package app.dogewallet.core

import java.math.BigInteger
import java.nio.ByteBuffer

data class HDKey(
    val privateKey: ByteArray,
    val chainCode: ByteArray,
) {
    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is HDKey) return false
        return privateKey.contentEquals(other.privateKey) && chainCode.contentEquals(other.chainCode)
    }

    override fun hashCode(): Int = privateKey.contentHashCode() * 31 + chainCode.contentHashCode()
}

object Bip32 {
    private val N = BigInteger("FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141", 16)
    const val HARDENED: Int = 0x80000000.toInt()

    fun masterKey(seed: ByteArray): HDKey {
        val I = Hashes.hmacSha512("Bitcoin seed".toByteArray(Charsets.UTF_8), seed)
        val key = I.copyOfRange(0, 32)
        val chain = I.copyOfRange(32, 64)
        val k = BigInteger(1, key)
        require(k > BigInteger.ZERO && k < N) { "invalid BIP32 master key" }
        return HDKey(key, chain)
    }

    fun derivePath(seed: ByteArray, path: String): HDKey {
        require(path.startsWith("m/")) { "path must start with m/" }
        var node = masterKey(seed)
        val parts = path.removePrefix("m/").split('/')
        for (part in parts) {
            val hardened = part.endsWith("'") || part.endsWith("h") || part.endsWith("H")
            val index = part.trimEnd('\'', 'h', 'H').toInt()
            node = ckdPriv(node, if (hardened) index or HARDENED else index)
        }
        return node
    }

    fun ckdPriv(parent: HDKey, index: Int): HDKey {
        val data = if (index and HARDENED != 0) {
            byteArrayOf(0) + parent.privateKey + ser32(index)
        } else {
            Secp256k1.publicKeyCompressed(parent.privateKey) + ser32(index)
        }
        val I = Hashes.hmacSha512(parent.chainCode, data)
        val il = BigInteger(1, I.copyOfRange(0, 32))
        require(il < N) { "invalid BIP32 child IL" }
        val child = il.add(BigInteger(1, parent.privateKey)).mod(N)
        require(child != BigInteger.ZERO) { "invalid BIP32 child key" }
        return HDKey(child.toFixed32(), I.copyOfRange(32, 64))
    }

    private fun ser32(i: Int): ByteArray =
        ByteBuffer.allocate(4).putInt(i).array()

    private fun BigInteger.toFixed32(): ByteArray {
        val raw = toByteArray()
        val out = ByteArray(32)
        when {
            raw.size == 32 -> return raw
            raw.size == 33 && raw[0] == 0.toByte() -> System.arraycopy(raw, 1, out, 0, 32)
            raw.size < 32 -> System.arraycopy(raw, 0, out, 32 - raw.size, raw.size)
            else -> error("key does not fit in 32 bytes")
        }
        return out
    }
}
