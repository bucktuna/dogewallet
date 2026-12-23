package app.dogewallet.core

import java.security.SecureRandom

object BackupQuiz {
    const val WORD_COUNT = 12
    const val QUESTION_COUNT = 3

    fun positions(random: SecureRandom = SecureRandom()): List<Int> {
        val pool = (1..WORD_COUNT).toMutableList()
        for (index in pool.lastIndex downTo 1) {
            val swapIndex = random.nextInt(index + 1)
            val current = pool[index]
            pool[index] = pool[swapIndex]
            pool[swapIndex] = current
        }
        return pool.take(QUESTION_COUNT).sorted()
    }

    fun verify(mnemonic: String, positions: List<Int>, answers: List<String>): Boolean {
        val words = mnemonic.trim().split(Regex("\\s+")).map { it.lowercase() }
        if (words.size != WORD_COUNT) return false
        if (positions.size != QUESTION_COUNT || answers.size != positions.size) return false
        if (positions.toSet().size != positions.size) return false
        return positions.zip(answers).all { (position, answer) ->
            if (position !in 1..WORD_COUNT) return@all false
            val normalized = answer.trim().lowercase()
            normalized.isNotEmpty() && normalized == words[position - 1]
        }
    }
}
