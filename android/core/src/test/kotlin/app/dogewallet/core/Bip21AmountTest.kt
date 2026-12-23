package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class Bip21AmountTest {
    private val address = "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"

    @Test
    fun validSingleAmountPasses() {
        val parsed = DogecoinAddress.parsePaymentUri("dogecoin:$address?amount=1.25", DogecoinNetwork.MAINNET)
        assertEquals(address, parsed.first)
        assertEquals(125_000_000L, parsed.second)
    }

    @Test
    fun duplicateAmountIsRejected() {
        val error = assertThrows(IllegalArgumentException::class.java) {
            DogecoinAddress.parsePaymentUri("dogecoin:$address?amount=1&amount=100", DogecoinNetwork.MAINNET)
        }
        assertTrue(error.message!!.contains("more than one amount"))
    }

    @Test
    fun mixedCaseDuplicateAmountIsRejected() {
        val error = assertThrows(IllegalArgumentException::class.java) {
            DogecoinAddress.parsePaymentUri("dogecoin:$address?amount=1&AMOUNT=100", DogecoinNetwork.MAINNET)
        }
        assertTrue(error.message!!.contains("more than one amount"))
    }

    @Test
    fun emptyOrInvalidAmountIsRejected() {
        val empty = assertThrows(IllegalArgumentException::class.java) {
            DogecoinAddress.parsePaymentUri("dogecoin:$address?amount=", DogecoinNetwork.MAINNET)
        }
        assertTrue(empty.message!!.contains("invalid amount"))

        val unparsable = assertThrows(IllegalArgumentException::class.java) {
            DogecoinAddress.parsePaymentUri("dogecoin:$address?amount=abc", DogecoinNetwork.MAINNET)
        }
        assertTrue(unparsable.message!!.contains("invalid amount"))

        val outOfRange = assertThrows(IllegalArgumentException::class.java) {
            DogecoinAddress.parsePaymentUri("dogecoin:$address?amount=10000000001", DogecoinNetwork.MAINNET)
        }
        assertTrue(outOfRange.message!!.contains("invalid amount"))
    }
}
