package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class RefreshEpochTest {
    @Test
    fun currentGenerationAndNetworkAreAccepted() {
        assertTrue(RefreshEpoch.accepts(4, 4, "mainnet", "mainnet"))
    }

    @Test
    fun staleGenerationIsRejected() {
        assertFalse(RefreshEpoch.accepts(3, 4, "mainnet", "mainnet"))
    }

    @Test
    fun mismatchedNetworkIsRejected() {
        assertFalse(RefreshEpoch.accepts(4, 4, "mainnet", "testnet"))
    }
}
