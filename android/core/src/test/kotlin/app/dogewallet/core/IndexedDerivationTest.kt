package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class IndexedDerivationTest {
    private val mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"

    @Test
    fun defaultIndexMatchesExistingVector() {
        val account = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        assertEquals("m/44'/3'/0'/0/0", account.derivationPath)
        assertEquals("DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC", account.address)

        val explicit = WalletFactory.accountFromMnemonic(
            mnemonic,
            DogecoinNetwork.MAINNET,
            change = 0u,
            addressIndex = 0u,
        )
        assertEquals(account.address, explicit.address)
        assertEquals(account.derivationPath, explicit.derivationPath)
    }

    @Test
    fun addressIndexAndChangeDeriveDistinctValidAddresses() {
        val receive0 = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        val receive1 = WalletFactory.accountFromMnemonic(
            mnemonic,
            DogecoinNetwork.MAINNET,
            change = 0u,
            addressIndex = 1u,
        )
        val change1 = WalletFactory.accountFromMnemonic(
            mnemonic,
            DogecoinNetwork.MAINNET,
            change = 1u,
            addressIndex = 0u,
        )

        assertEquals("m/44'/3'/0'/0/1", receive1.derivationPath)
        assertEquals("m/44'/3'/0'/1/0", change1.derivationPath)
        assertTrue(DogecoinAddress.isValid(receive1.address, DogecoinNetwork.MAINNET))
        assertTrue(DogecoinAddress.isValid(change1.address, DogecoinNetwork.MAINNET))
        assertNotEquals(receive0.address, receive1.address)
        assertNotEquals(receive0.address, change1.address)
        assertNotEquals(receive1.address, change1.address)
    }

    @Test
    fun hardenedIndicesAreRejected() {
        val hardenedIndex = assertThrows(IllegalArgumentException::class.java) {
            WalletFactory.accountFromMnemonic(
                mnemonic,
                DogecoinNetwork.MAINNET,
                change = 0u,
                addressIndex = 0x80000000u,
            )
        }
        assertTrue(hardenedIndex.message!!.contains("invalid"))

        val hardenedChange = assertThrows(IllegalArgumentException::class.java) {
            WalletFactory.accountFromMnemonic(
                mnemonic,
                DogecoinNetwork.MAINNET,
                change = 0x80000000u,
                addressIndex = 0u,
            )
        }
        assertTrue(hardenedChange.message!!.contains("invalid"))
    }
}
