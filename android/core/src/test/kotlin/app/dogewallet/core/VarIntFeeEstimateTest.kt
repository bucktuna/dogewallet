package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class VarIntFeeEstimateTest {
    @Test
    fun varIntSizeBoundaries() {
        assertEquals(1, CoinSelection.varIntSize(1))
        assertEquals(1, CoinSelection.varIntSize(252))
        assertEquals(3, CoinSelection.varIntSize(253))
        assertEquals(3, CoinSelection.varIntSize(0xFFFF))
        assertEquals(5, CoinSelection.varIntSize(0x1_0000))
    }

    @Test
    fun estimatedSizeAndFeeAtOneTwoHundredFiftyTwoAndTwoHundredFiftyThreeInputs() {
        assertEstimate(inputCount = 1, outputCount = 1, expectedSize = 192)
        assertEstimate(inputCount = 252, outputCount = 1, expectedSize = 37_340)
        assertEstimate(inputCount = 253, outputCount = 1, expectedSize = 37_490)

        val size252 = CoinSelection.estimateSize(252, 1)
        val size253 = CoinSelection.estimateSize(253, 1)
        assertEquals(size252 + CoinSelection.P2PKH_INPUT_SIZE_BYTES + 2, size253)
        assertEquals(
            Amount.estimateFee(252, 1) + (CoinSelection.P2PKH_INPUT_SIZE_BYTES + 2) * Amount.FEE_KOINU_PER_BYTE,
            Amount.estimateFee(253, 1),
        )
    }

    private fun assertEstimate(inputCount: Int, outputCount: Int, expectedSize: Int) {
        assertEquals(expectedSize, CoinSelection.estimateSize(inputCount, outputCount))
        assertEquals(expectedSize, Amount.estimateSize(inputCount, outputCount))
        val rated = expectedSize.toLong() * Amount.FEE_KOINU_PER_BYTE
        assertEquals(maxOf(Amount.MIN_TX_FEE_KOINU, rated), Amount.estimateFee(inputCount, outputCount))
    }

    @Test
    fun feeRateAndMinimumFloor() {
        assertEquals(10_000L, Amount.FEE_KOINU_PER_BYTE)
        assertEquals(1_000_000L, Amount.MIN_TX_FEE_KOINU)
        assertEquals(1_000_000L, Amount.feeForSize(1))
        assertEquals(1_000_000L, Amount.feeForSize(99))
        assertEquals(1_000_000L, Amount.feeForSize(100))
        assertEquals(1_010_000L, Amount.feeForSize(101))
        assertEquals(1_920_000L, Amount.estimateFee(1, 1))
        assertEquals(Amount.estimateFee(1, 1), Amount.feeForSize(192))
    }
}
