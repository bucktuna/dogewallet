package app.dogewallet.core

import java.security.SecureRandom
import java.text.Normalizer

object Bip39 {
    private val allowedWordCounts = setOf(12, 15, 18, 21, 24)

    private val wordlist: List<String> by lazy {
        val stream = Bip39::class.java.classLoader.getResourceAsStream("bip39-english.txt")
            ?: error("missing BIP39 English wordlist")
        stream.bufferedReader().readLines().filter { it.isNotBlank() }.also {
            check(it.size == 2048) { "BIP39 wordlist must contain 2048 words" }
        }
    }

    private val indexByWord: Map<String, Int> by lazy {
        wordlist.withIndex().associate { it.value to it.index }
    }

    fun generateMnemonic(random: SecureRandom = SecureRandom()): String {
        val entropy = ByteArray(16)
        random.nextBytes(entropy)
        return entropyToMnemonic(entropy)
    }

    fun entropyToMnemonic(entropy: ByteArray): String {
        require(entropy.size == 16) { "Dogewallet uses 12-word mnemonics (128-bit entropy)" }
        val checksumBits = (Hashes.sha256(entropy)[0].toInt() and 0xff) ushr 4
        var bits = 0
        var bitCount = 0
        val words = ArrayList<String>(12)
        fun push(value: Int, count: Int) {
            bits = (bits shl count) or value
            bitCount += count
            while (bitCount >= 11) {
                bitCount -= 11
                val index = (bits ushr bitCount) and 0x7ff
                words.add(wordlist[index])
            }
        }
        for (b in entropy) push(b.toInt() and 0xff, 8)
        push(checksumBits, 4)
        check(words.size == 12)
        return words.joinToString(" ")
    }

    fun normalize(mnemonic: String): String =
        nfkd(mnemonic).trim().lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")

    fun validate(mnemonic: String): Boolean {
        return try {
            requireSafeMnemonicInput(mnemonic)
            mnemonicToEntropy(normalize(mnemonic))
            true
        } catch (_: Exception) {
            false
        }
    }

    fun mnemonicToEntropy(mnemonic: String): ByteArray {
        requireSafeMnemonicInput(mnemonic)
        val words = normalize(mnemonic).split(' ')
        require(words.size in allowedWordCounts) { "recovery phrase must be 12, 15, 18, 21, or 24 words" }
        val checksumBits = words.size / 3
        val entropySize = (words.size * 11 - checksumBits) / 8
        var bits = 0
        var bitCount = 0
        val entropy = ByteArray(entropySize)
        var entropyIndex = 0
        for (word in words) {
            val index = indexByWord[word] ?: error("unknown BIP39 word")
            bits = (bits shl 11) or index
            bitCount += 11
            while (bitCount >= 8 && entropyIndex < entropySize) {
                bitCount -= 8
                entropy[entropyIndex++] = ((bits ushr bitCount) and 0xff).toByte()
            }
        }
        require(entropyIndex == entropySize && bitCount == checksumBits) { "invalid mnemonic bit length" }
        val checksum = bits and ((1 shl checksumBits) - 1)
        val expected = (Hashes.sha256(entropy)[0].toInt() and 0xff) ushr (8 - checksumBits)
        require(checksum == expected) { "invalid recovery phrase checksum" }
        return entropy
    }

    fun mnemonicToSeed(mnemonic: String, passphrase: String = ""): ByteArray {
        requireSafeMnemonicInput(mnemonic)
        val normalized = nfkd(normalize(mnemonic))
        require(validate(normalized)) { "invalid recovery phrase" }
        val salt = ("mnemonic" + nfkd(passphrase)).toByteArray(Charsets.UTF_8)
        return Hashes.pbkdf2HmacSha512(normalized.toCharArray(), salt, 2048, 64)
    }

    private fun nfkd(value: String): String = Normalizer.normalize(value, Normalizer.Form.NFKD)

    private fun requireSafeMnemonicInput(mnemonic: String) {
        require(mnemonic.length <= 2048) { "recovery phrase is too long" }
        require(
            mnemonic.none { ch ->
                ch.code == 0x7F || (ch.code < 0x20 && ch.code != 0x09 && ch.code != 0x0A && ch.code != 0x0D)
            },
        ) { "invalid recovery phrase" }
    }
}
