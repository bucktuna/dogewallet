package app.dogewallet.core

/**
 * Exact Dogecoin amounts in koinu. 1 DOGE = 100_000_000 koinu.
 * All arithmetic is 64-bit integer; never use floating point for money.
 */
object Amount {
    const val KOINU_PER_DOGE: Long = 100_000_000L
    const val DUST_KOINU: Long = 1_000_000L // 0.01 DOGE soft dust / change discard
    const val HARD_DUST_KOINU: Long = 100_000L // 0.001 DOGE
    const val FEE_KOINU_PER_BYTE: Long = 1_000L // 0.01 DOGE/kB

    fun parseDoge(input: String): Long {
        val text = input.trim()
        require(text.isNotEmpty()) { "amount is empty" }
        require(text.matches(Regex("""\d+(\.\d{1,8})?"""))) { "invalid DOGE amount" }
        val parts = text.split('.')
        val whole = parts[0].toLong()
        val frac = if (parts.size == 2) parts[1].padEnd(8, '0') else "00000000"
        val koinu = Math.addExact(Math.multiplyExact(whole, KOINU_PER_DOGE), frac.toLong())
        require(koinu >= 0) { "amount overflow" }
        return koinu
    }

    fun formatDoge(koinu: Long): String {
        val sign = if (koinu < 0) "-" else ""
        val abs = kotlin.math.abs(koinu)
        val whole = abs / KOINU_PER_DOGE
        val frac = abs % KOINU_PER_DOGE
        return if (frac == 0L) {
            "$sign$whole"
        } else {
            val fracText = frac.toString().padStart(8, '0').trimEnd('0')
            "$sign$whole.$fracText"
        }
    }

    fun estimateFee(inputCount: Int, outputCount: Int): Long {
        val size = 10 + (148 * inputCount) + (34 * outputCount)
        return size.toLong() * FEE_KOINU_PER_BYTE
    }
}
