package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class PrevTxVerificationTest {
    private val rawHex =
        "01000000011111111111111111111111111111111111111111111111111111111111111111000000006b483045022100a0904019a8441bb05a94f695bc1a07b277d2ca1d40a5ee9094b8639c084693ae0220653c6466e39265699fed484c17ed1fdbd10455e121381ac7e92b07db30e8e557012102cc6b0dc33aabcf3a23643e5e2919a80c50fb3dd2129ce409bbc5f0d4643d05e0ffffffff0200ca9a3b000000001976a9143bf96544e911ca728f5fabf5a4f3b65deab684c488ac30b567ee000000001976a9144a483568665dcdfa68dd58a1f62893448a64333988ac00000000"
    private val txid = "cacd8bcc8018d7e80ef9e215dfdded93d98b0652d3c8e5775230475fc3166e32"
    private val walletScriptHex = "76a9144a483568665dcdfa68dd58a1f62893448a64333988ac"
    private val changeValue = 3_999_774_000L
    private val walletScript = Hex.decode(walletScriptHex)

    @Test
    fun validPrevTxVerification() {
        val parsed = TransactionParser.parse(rawHex)
        assertEquals(txid, parsed.txid)
        assertEquals(2, parsed.outputs.size)
        assertEquals(changeValue, parsed.outputs[1].valueKoinu)
        assertEquals(walletScriptHex, Hex.encode(parsed.outputs[1].scriptPubKey))
        UtxoVerifier.verify(Utxo(txid, 1, changeValue, walletScriptHex), rawHex, walletScript)
    }

    @Test
    fun tamperedValueKoinuRejected() {
        assertThrows(IllegalArgumentException::class.java) {
            UtxoVerifier.verify(Utxo(txid, 1, changeValue + 1), rawHex, walletScript)
        }
    }

    @Test
    fun mismatchedTxHashRejected() {
        val tampered = rawHex.replaceRange(20, 22, "00")
        assertThrows(IllegalArgumentException::class.java) {
            UtxoVerifier.verify(Utxo(txid, 1, changeValue), tampered, walletScript)
        }
    }

    @Test
    fun mismatchedScriptPubKeyRejected() {
        assertThrows(IllegalArgumentException::class.java) {
            UtxoVerifier.verify(Utxo(txid, 0, 1_000_000_000L), rawHex, walletScript)
        }
    }

    @Test
    fun outOfRangeVoutRejected() {
        assertThrows(IllegalArgumentException::class.java) {
            UtxoVerifier.verify(Utxo(txid, 2, changeValue), rawHex, walletScript)
        }
    }

    @Test
    fun feeAboveMaxRejected() {
        val account = WalletFactory.accountFromMnemonic(
            "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about",
            DogecoinNetwork.MAINNET,
        )
        val huge = Amount.MAX_TX_FEE_KOINU + 2_000_000_000L
        val preview = SendPreview(
            recipient = account.address,
            amountKoinu = 1_000_000_000L,
            feeKoinu = huge,
            changeKoinu = 0,
            sendMax = false,
            plan = SpendPlan(
                selected = listOf(Utxo("11".repeat(32), 0, 1_000_000_000L + huge)),
                amountKoinu = 1_000_000_000L,
                feeKoinu = huge,
                changeKoinu = 0,
                sendMax = false,
            ),
            highFeeWarning = true,
        )
        assertThrows(IllegalArgumentException::class.java) {
            SpendService.sign(account, preview)
        }
        assertThrows(IllegalArgumentException::class.java) {
            Amount.requireFeeWithinCap(Amount.MAX_TX_FEE_KOINU + 1)
        }
    }

    @Test
    fun highFeeWarningDetection() {
        assertFalse(Amount.isHighFee(226_000L, 226))
        assertTrue(Amount.isHighFee(Amount.HIGH_TX_FEE_KOINU, 226))
        assertTrue(Amount.isHighFee(1_001_000_000L, 1_000))
        assertFalse(Amount.isHighFee(99_999_999L, 10_000))
    }
}
