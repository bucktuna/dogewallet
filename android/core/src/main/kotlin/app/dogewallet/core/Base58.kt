package app.dogewallet.core

import java.math.BigInteger
import java.security.MessageDigest

object Base58 {
    private const val ALPHABET = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
    private val INDEX = IntArray(128) { -1 }.also { table ->
        ALPHABET.forEachIndexed { i, c -> table[c.code] = i }
    }

    fun encode(data: ByteArray): String {
        if (data.isEmpty()) return ""
        var zeros = 0
        while (zeros < data.size && data[zeros] == 0.toByte()) zeros++
        var n = BigInteger(1, data)
        val sb = StringBuilder()
        val fiftyEight = BigInteger.valueOf(58)
        while (n > BigInteger.ZERO) {
            val divRem = n.divideAndRemainder(fiftyEight)
            n = divRem[0]
            sb.append(ALPHABET[divRem[1].toInt()])
        }
        repeat(zeros) { sb.append('1') }
        return sb.reverse().toString()
    }

    fun decode(text: String): ByteArray {
        require(text.isNotEmpty()) { "empty Base58 string" }
        var zeros = 0
        while (zeros < text.length && text[zeros] == '1') zeros++
        var n = BigInteger.ZERO
        val fiftyEight = BigInteger.valueOf(58)
        for (ch in text) {
            val code = ch.code
            require(code < 128 && INDEX[code] >= 0) { "invalid Base58 character" }
            n = n.multiply(fiftyEight).add(BigInteger.valueOf(INDEX[code].toLong()))
        }
        val decoded = if (n == BigInteger.ZERO) ByteArray(0) else n.toByteArray().let {
            if (it.isNotEmpty() && it[0] == 0.toByte()) it.copyOfRange(1, it.size) else it
        }
        return ByteArray(zeros) + decoded
    }

    fun encodeCheck(payload: ByteArray): String {
        val checksum = Hashes.hash256(payload).copyOfRange(0, 4)
        return encode(payload + checksum)
    }

    fun decodeCheck(text: String): ByteArray {
        val raw = decode(text)
        require(raw.size >= 4) { "Base58Check payload too short" }
        val payload = raw.copyOfRange(0, raw.size - 4)
        val checksum = raw.copyOfRange(raw.size - 4, raw.size)
        val expected = Hashes.hash256(payload).copyOfRange(0, 4)
        require(MessageDigest.isEqual(checksum, expected)) { "invalid Base58Check checksum" }
        return payload
    }
}
