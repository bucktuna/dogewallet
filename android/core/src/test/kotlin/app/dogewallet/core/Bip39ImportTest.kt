package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class Bip39ImportTest {
    private val twelveWord = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
    private val twentyFourWord =
        "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon art"

    @Test
    fun nfcAndNfkdPassphrasesProduceTheSameSeed() {
        val nfc = "caf\u00e9"
        val nfkd = "cafe\u0301"
        assertTrue(nfc != nfkd)
        val nfcSeed = Bip39.mnemonicToSeed(twelveWord, nfc)
        val nfkdSeed = Bip39.mnemonicToSeed(twelveWord, nfkd)
        assertArrayEquals(nfcSeed, nfkdSeed)
        assertEquals(64, nfcSeed.size)
    }

    @Test
    fun twentyFourWordMnemonicValidatesAndDerivesAddress() {
        assertTrue(Bip39.validate(twentyFourWord))
        assertEquals(32, Bip39.mnemonicToEntropy(twentyFourWord).size)
        assertEquals(64, Bip39.mnemonicToSeed(twentyFourWord).size)
        val account = WalletFactory.accountFromMnemonic(twentyFourWord, DogecoinNetwork.MAINNET)
        assertTrue(DogecoinAddress.isValid(account.address, DogecoinNetwork.MAINNET))
        assertEquals(24, account.mnemonic.split(" ").size)
    }

    @Test
    fun invalidWordCountAndBadChecksumAreRejected() {
        val thirteen = "$twelveWord abandon"
        assertFalse(Bip39.validate(thirteen))
        assertThrows(IllegalArgumentException::class.java) { Bip39.mnemonicToEntropy(thirteen) }
        assertThrows(IllegalArgumentException::class.java) { Bip39.mnemonicToSeed(thirteen) }

        val badChecksum = List(12) { "abandon" }.joinToString(" ")
        assertFalse(Bip39.validate(badChecksum))
        assertThrows(IllegalArgumentException::class.java) { Bip39.mnemonicToEntropy(badChecksum) }
        assertThrows(IllegalArgumentException::class.java) { Bip39.mnemonicToSeed(badChecksum) }
    }
}
