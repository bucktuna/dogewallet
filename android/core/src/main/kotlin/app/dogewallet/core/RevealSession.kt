package app.dogewallet.core

data class RevealSession(
    val phrase: String? = null,
    val expiresAtEpochMs: Long? = null,
) {
    val isRevealed: Boolean get() = phrase != null

    fun remainingSeconds(nowMs: Long): Int {
        val expires = expiresAtEpochMs ?: return 0
        if (phrase == null) return 0
        val remainingMs = expires - nowMs
        if (remainingMs <= 0) return 0
        return ((remainingMs + 999) / 1000).toInt()
    }

    companion object {
        val hidden = RevealSession()
    }
}

object RevealSessionMachine {
    const val TIMEOUT_MS: Long = 60_000L

    fun reveal(phrase: String, nowMs: Long): RevealSession =
        RevealSession(phrase = phrase, expiresAtEpochMs = nowMs + TIMEOUT_MS)

    fun hide(session: RevealSession): RevealSession {
        session.phrase
        return RevealSession.hidden
    }

    fun dismiss(session: RevealSession): RevealSession = hide(session)

    fun backgroundOrLock(session: RevealSession): RevealSession = hide(session)

    fun tick(session: RevealSession, nowMs: Long): RevealSession {
        val expires = session.expiresAtEpochMs
        if (session.phrase == null || expires == null) return RevealSession.hidden
        return if (nowMs >= expires) RevealSession.hidden else session
    }
}
