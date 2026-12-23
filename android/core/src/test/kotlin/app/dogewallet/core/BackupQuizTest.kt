package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class BackupQuizTest {
    private val mnemonic = "abandon ability able about above absent absorb abstract absurd abuse access accident"

    @Test
    fun positionsAreDistinctSortedAndInRange() {
        repeat(40) {
            val positions = BackupQuiz.positions()
            assertEquals(3, positions.size)
            assertEquals(positions.sorted(), positions)
            assertEquals(3, positions.toSet().size)
            assertTrue(positions.all { it in 1..12 })
        }
    }

    @Test
    fun exactMatchPasses() {
        assertTrue(BackupQuiz.verify(mnemonic, listOf(2, 7, 11), listOf("ability", "absorb", "access")))
    }

    @Test
    fun trimmedMixedCasePasses() {
        assertTrue(
            BackupQuiz.verify(
                mnemonic,
                listOf(2, 7, 11),
                listOf("  Ability ", "ABSORB", "Access\n"),
            )
        )
    }

    @Test
    fun wrongOrMissingWordFails() {
        assertFalse(BackupQuiz.verify(mnemonic, listOf(2, 7, 11), listOf("ability", "wrong", "access")))
        assertFalse(BackupQuiz.verify(mnemonic, listOf(2, 7, 11), listOf("ability", "   ", "access")))
        assertFalse(BackupQuiz.verify(mnemonic, listOf(2, 7, 11), listOf("ability", "absorb")))
    }
}
