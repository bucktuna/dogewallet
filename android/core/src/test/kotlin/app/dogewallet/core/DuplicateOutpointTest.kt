package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class DuplicateOutpointTest {
    private val mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
    private val script = ByteArray(25) { 0x51 }

    @Test
    fun coinSelectionRejectsDuplicateOutpoints() {
        val duplicate = listOf(
            Utxo("aa".repeat(32), 0, 2_000_000_000L),
            Utxo("aa".repeat(32), 0, 2_000_000_000L),
        )
        val error = assertThrows(IllegalArgumentException::class.java) {
            CoinSelection.plan(duplicate, 1_000_000_000L, false, script, script)
        }
        assertTrue(error.message!!.contains("duplicate outpoint"))
    }

    @Test
    fun coinSelectionRejectsCaseInsensitiveTxidDuplicates() {
        val duplicate = listOf(
            Utxo("AA".repeat(32), 1, 2_000_000_000L),
            Utxo("aa".repeat(32), 1, 3_000_000_000L),
        )
        val error = assertThrows(IllegalArgumentException::class.java) {
            CoinSelection.plan(duplicate, null, true, script, script)
        }
        assertTrue(error.message!!.contains("duplicate outpoint"))
    }

    @Test
    fun signingRejectsDuplicateOutpoints() {
        val account = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        val changeScript = DogecoinAddress.p2pkhScript(Hashes.hash160(account.publicKeyCompressed))
        val inputs = listOf(
            UnsignedInput("bb".repeat(32), 0, 2_000_000_000L, changeScript),
            UnsignedInput("BB".repeat(32), 0, 2_000_000_000L, changeScript),
        )
        val outputs = listOf(TxOutput(3_000_000_000L, changeScript.copyOf()))
        val error = assertThrows(IllegalArgumentException::class.java) {
            DogecoinTransaction.buildAndSign(inputs, outputs, account.privateKey, account.publicKeyCompressed)
        }
        assertTrue(error.message!!.contains("duplicate outpoint"))
    }

    @Test
    fun spendServiceRejectsDuplicateSelectedOutpoints() {
        val account = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        val preview = SendPreview(
            recipient = account.address,
            amountKoinu = 1_000_000_000L,
            feeKoinu = 300_000L,
            changeKoinu = 0,
            sendMax = false,
            plan = SpendPlan(
                selected = listOf(
                    Utxo("cc".repeat(32), 2, 1_000_000_000L),
                    Utxo("CC".repeat(32), 2, 1_000_000_000L),
                ),
                amountKoinu = 1_000_000_000L,
                feeKoinu = 300_000L,
                changeKoinu = 0,
                sendMax = false,
            ),
            highFeeWarning = false,
        )
        val error = assertThrows(IllegalArgumentException::class.java) {
            SpendService.sign(account, preview)
        }
        assertTrue(error.message!!.contains("duplicate outpoint"))
    }

    @Test
    fun multiInputSigningUsesDistinctIndexes() {
        val account = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        val preview = SpendService.preview(
            account = account,
            utxos = listOf(
                Utxo("11".repeat(32), 0, 3_000_000_000L),
                Utxo("22".repeat(32), 1, 2_000_000_000L),
            ),
            recipient = account.address,
            amountKoinu = null,
            sendMax = true,
        )
        val signed = SpendService.sign(account, preview)
        val parsed = TransactionParser.parse(signed.rawHex)
        assertEquals(2, parsed.inputs.size)

        val changeScript = DogecoinAddress.p2pkhScript(Hashes.hash160(account.publicKeyCompressed))
        val unsigned = preview.plan.selected.map { utxo ->
            UnsignedInput(utxo.txid, utxo.vout, utxo.valueKoinu, changeScript.copyOf())
        }
        val sighash0 = DogecoinTransaction.signatureHash(unsigned, parsed.outputs, 0)
        val sighash1 = DogecoinTransaction.signatureHash(unsigned, parsed.outputs, 1)
        assertFalse(sighash0.contentEquals(sighash1))

        parsed.inputs.forEachIndexed { index, input ->
            val der = derSignature(input.scriptSig)
            val sighash = DogecoinTransaction.signatureHash(unsigned, parsed.outputs, index)
            assertTrue(Secp256k1.verifyDigest(account.publicKeyCompressed, sighash, der))
            val other = DogecoinTransaction.signatureHash(unsigned, parsed.outputs, 1 - index)
            assertFalse(Secp256k1.verifyDigest(account.publicKeyCompressed, other, der))
        }
    }

    private fun derSignature(scriptSig: ByteArray): ByteArray {
        val sigLen = scriptSig[0].toInt() and 0xff
        return scriptSig.copyOfRange(1, sigLen)
    }
}
