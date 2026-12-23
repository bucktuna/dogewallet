package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Test

class CoinSelectionTest {
    private val script = ByteArray(25) { 0x51 }

    @Test
    fun selectsLargestFirstAndKeepsChange() {
        val utxos = listOf(
            Utxo("aa".repeat(32), 0, 2_000_000_000L),
            Utxo("bb".repeat(32), 1, 500_000_000L),
        )
        val plan = CoinSelection.plan(utxos, 1_000_000_000L, false, script, script)
        assertEquals(1, plan.selected.size)
        assertEquals(2_000_000_000L, plan.selected[0].valueKoinu)
        val fee = Amount.estimateFee(1, 2)
        assertEquals(fee, plan.feeKoinu)
        assertEquals(2_000_000_000L - 1_000_000_000L - fee, plan.changeKoinu)
    }

    @Test
    fun discardsSubDustChangeIntoFee() {
        val feeNoChange = Amount.estimateFee(1, 1)
        val amount = 1_000_000_000L
        val value = amount + feeNoChange + 500_000L // leftover below 0.01 DOGE dust
        val plan = CoinSelection.plan(listOf(Utxo("cc".repeat(32), 0, value)), amount, false, script, script)
        assertEquals(0L, plan.changeKoinu)
        assertEquals(value - amount, plan.feeKoinu)
    }

    @Test
    fun rejectsDustSend() {
        assertThrows(IllegalArgumentException::class.java) {
            CoinSelection.plan(listOf(Utxo("dd".repeat(32), 0, 5_000_000_000L)), 999_999L, false, script, script)
        }
    }

    @Test
    fun maxSubtractsFee() {
        val utxos = listOf(Utxo("ee".repeat(32), 0, 3_000_000_000L))
        val plan = CoinSelection.plan(utxos, null, true, script, script)
        assertEquals(Amount.estimateFee(1, 1), plan.feeKoinu)
        assertEquals(3_000_000_000L - plan.feeKoinu, plan.amountKoinu)
    }

    @Test
    fun sendMaxSkipsDustUtxosAndKeepsEconomicalOnes() {
        val cost = CoinSelection.MARGINAL_P2PKH_INPUT_COST_KOINU
        assertEquals(1_480_000L, cost)
        val economical = Utxo("aa".repeat(32), 0, 3_000_000_000L)
        val justEconomical = Utxo("bb".repeat(32), 1, cost + 1)
        val atThreshold = Utxo("cc".repeat(32), 0, cost)
        val dust = Utxo("dd".repeat(32), 0, 100_000L)
        val plan = CoinSelection.plan(
            listOf(economical, justEconomical, atThreshold, dust),
            null,
            true,
            script,
            script,
        )
        assertEquals(setOf(economical.txid, justEconomical.txid), plan.selected.map { it.txid }.toSet())
        assertEquals(true, plan.selected.none { it.valueKoinu <= cost })
        val sweptFee = Amount.estimateFee(4, 1)
        val sweptPayout = 3_000_000_000L + (cost + 1) + cost + 100_000L - sweptFee
        assertEquals(true, plan.amountKoinu > sweptPayout)
    }

    @Test
    fun sendMaxWithOnlyDustUtxosFailsInsufficientFunds() {
        val error = assertThrows(IllegalStateException::class.java) {
            CoinSelection.plan(
                listOf(
                    Utxo("11".repeat(32), 0, 100_000L),
                    Utxo("22".repeat(32), 1, CoinSelection.MARGINAL_P2PKH_INPUT_COST_KOINU),
                ),
                null,
                true,
                script,
                script,
            )
        }
        assertEquals("insufficient funds", error.message)
    }
}
