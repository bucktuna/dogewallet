package app.dogewallet.core

import app.dogewallet.core.network.ApiUrl
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class InputGuardTest {
    private val mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
    private val address = "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"

    @Test
    fun amountParserRejectsUnsafeStringsAndKeepsValidOnes() {
        assertEquals(100_000_000L, Amount.parseDoge("1"))
        assertEquals(50_000_000L, Amount.parseDoge("0.5"))
        assertEquals(1_234_567_890L, Amount.parseDoge("12.34567890"))

        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("") }
        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("   ") }
        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("+1") }
        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("-1") }
        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("0") }
        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("1e5") }
        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("1.2.3") }
        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("1.123456789") }
        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("١") }
        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("1\u0007") }
    }

    @Test
    fun addressUrlAndMnemonicGuards() {
        DogecoinAddress.decode(address, DogecoinNetwork.MAINNET)
        assertThrows(IllegalArgumentException::class.java) {
            DogecoinAddress.decode("$address\u0007", DogecoinNetwork.MAINNET)
        }
        assertThrows(IllegalArgumentException::class.java) {
            DogecoinAddress.decode("D".repeat(129), DogecoinNetwork.MAINNET)
        }
        assertThrows(IllegalArgumentException::class.java) {
            DogecoinAddress.parsePaymentUri("dogecoin:$address\u0007", DogecoinNetwork.MAINNET)
        }
        assertThrows(IllegalArgumentException::class.java) {
            DogecoinAddress.parsePaymentUri("a".repeat(2049), DogecoinNetwork.MAINNET)
        }

        assertEquals("https://example.com", ApiUrl.requireHttps("https://example.com"))
        assertThrows(IllegalArgumentException::class.java) { ApiUrl.requireHttps("https://example.com/\u0007") }
        assertThrows(IllegalArgumentException::class.java) {
            ApiUrl.requireHttps("https://example.com/" + "a".repeat(2048))
        }

        assertTrue(Bip39.validate(mnemonic))
        assertTrue(Bip39.validate(mnemonic.replace(" ", "\n")))
        assertFalse(Bip39.validate("$mnemonic\u0007"))
        assertFalse(Bip39.validate("abandon ".repeat(300)))
    }

    @Test
    fun transactionBuilderRejectsEmptyAndInvalidOutputs() {
        val account = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        val script = DogecoinAddress.p2pkhScript(Hashes.hash160(account.publicKeyCompressed))
        val input = UnsignedInput("11".repeat(32), 0, 2_000_000_000L, script)

        assertThrows(IllegalArgumentException::class.java) {
            DogecoinTransaction.buildAndSign(emptyList(), listOf(TxOutput(1_000_000_000L, script)), account.privateKey, account.publicKeyCompressed)
        }
        assertThrows(IllegalArgumentException::class.java) {
            DogecoinTransaction.buildAndSign(listOf(input), emptyList(), account.privateKey, account.publicKeyCompressed)
        }
        assertThrows(IllegalArgumentException::class.java) {
            DogecoinTransaction.buildAndSign(
                listOf(input),
                listOf(TxOutput(0L, script)),
                account.privateKey,
                account.publicKeyCompressed,
            )
        }
        assertThrows(IllegalArgumentException::class.java) {
            DogecoinTransaction.buildAndSign(
                listOf(input),
                listOf(TxOutput(1_000_000_000L, ByteArray(0))),
                account.privateKey,
                account.publicKeyCompressed,
            )
        }
    }
}
