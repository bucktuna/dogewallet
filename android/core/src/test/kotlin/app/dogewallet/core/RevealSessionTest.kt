package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class RevealSessionTest {
    @Test
    fun revealShowsPhraseAndStartsSixtySecondTimer() {
        val session = RevealSessionMachine.reveal("abandon about", 1_000L)
        assertEquals("abandon about", session.phrase)
        assertEquals(60, session.remainingSeconds(1_000L))
        assertTrue(session.isRevealed)
    }

    @Test
    fun manualHideClearsPhrase() {
        val revealed = RevealSessionMachine.reveal("abandon about", 1_000L)
        val hidden = RevealSessionMachine.hide(revealed)
        assertNull(hidden.phrase)
        assertFalse(hidden.isRevealed)
    }

    @Test
    fun dismissClearsPhrase() {
        val revealed = RevealSessionMachine.reveal("abandon about", 1_000L)
        assertNull(RevealSessionMachine.dismiss(revealed).phrase)
    }

    @Test
    fun backgroundOrLockClearsPhrase() {
        val revealed = RevealSessionMachine.reveal("abandon about", 1_000L)
        assertNull(RevealSessionMachine.backgroundOrLock(revealed).phrase)
    }

    @Test
    fun timeoutExpiresAfterSixtySeconds() {
        val revealed = RevealSessionMachine.reveal("abandon about", 1_000_000L)
        val stillVisible = RevealSessionMachine.tick(revealed, 1_059_000L)
        assertEquals("abandon about", stillVisible.phrase)
        assertEquals(1, stillVisible.remainingSeconds(1_059_000L))
        val expired = RevealSessionMachine.tick(revealed, 1_060_000L)
        assertNull(expired.phrase)
        assertEquals(0, expired.remainingSeconds(1_060_000L))
    }
}
