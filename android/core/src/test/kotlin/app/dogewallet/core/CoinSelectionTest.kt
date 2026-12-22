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
}
