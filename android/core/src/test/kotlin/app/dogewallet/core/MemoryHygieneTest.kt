package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class MemoryHygieneTest {
    private val mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"

    @Test
    fun walletAccountToStringRedactsSecrets() {
        val account = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        val text = account.toString()
        assertFalse(text.contains(account.mnemonic))
        assertFalse(text.contains(Hex.encode(account.privateKey)))
        assertFalse(text.contains(account.wif))
        assertTrue(text.contains(account.address))
    }

    @Test
    fun wipeZeroesPrivateKeyBuffer() {
        val account = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        assertFalse(account.privateKey.all { it == 0.toByte() })
        account.wipe()
        assertTrue(account.privateKey.all { it == 0.toByte() })
    }
}
