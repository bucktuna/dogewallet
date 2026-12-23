package app.dogewallet.core

/**
 * Exact Dogecoin amounts in koinu. 1 DOGE = 100_000_000 koinu.
 * All arithmetic is 64-bit integer; never use floating point for money.
 */
object Amount {
    const val KOINU_PER_DOGE: Long = 100_000_000L
    const val DUST_KOINU: Long = 1_000_000L // 0.01 DOGE soft dust / change discard
    const val HARD_DUST_KOINU: Long = 100_000L // 0.001 DOGE
    const val FEE_KOINU_PER_BYTE: Long = 10_000L // 0.1 DOGE/kB
    const val MIN_TX_FEE_KOINU: Long = 1_000_000L // 0.01 DOGE minimum relay fee
    const val MAX_TX_FEE_KOINU: Long = 10_000_000_000L // 100 DOGE, Dogecoin Core DEFAULT_TRANSACTION_MAXFEE
    const val HIGH_TX_FEE_PER_KB: Long = 1_000_000_000L // 10 DOGE/kB
    const val HIGH_TX_FEE_KOINU: Long = 100_000_000L // 1 DOGE
    const val MAX_MONEY_KOINU: Long = 1_000_000_000_000_000_000L // 10^18 koinu, Dogecoin Core MAX_MONEY

    fun parseDoge(input: String): Long {
        val text = input.trim()
        require(text.isNotEmpty()) { "amount is empty" }
        require(text.none { it.code < 0x20 || it.code == 0x7F }) { "invalid DOGE amount" }
        require(!text.startsWith("+") && !text.startsWith("-")) { "invalid DOGE amount" }
        require(text.matches(Regex("""[0-9]+(\.[0-9]{1,8})?"""))) { "invalid DOGE amount" }
        val parts = text.split('.')
        require(parts.size <= 2) { "invalid DOGE amount" }
        val whole = parts[0].toLongOrNull() ?: error("invalid DOGE amount")
        val frac = if (parts.size == 2) parts[1].padEnd(8, '0') else "00000000"
        val koinu = try {
            Math.addExact(Math.multiplyExact(whole, KOINU_PER_DOGE), frac.toLong())
        } catch (_: ArithmeticException) {
            throw IllegalArgumentException("amount overflow")
        }
        require(koinu > 0) { "invalid DOGE amount" }
        requireMoneyRange(koinu)
        return koinu
    }

    /**
     * Parse a signed decimal DOGE string into koinu without floating point.
     * Zero and negative values are allowed so SoChain unconfirmed balances work.
     */
    fun parseSignedDoge(input: String): Long {
        val text = input.trim()
        require(text.isNotEmpty()) { "amount is empty" }
        require(text.none { it.code < 0x20 || it.code == 0x7F }) { "invalid DOGE amount" }
        val negative = text.startsWith("-")
        val unsigned = if (negative) text.substring(1) else text
        require(unsigned.isNotEmpty() && !unsigned.startsWith("+") && !unsigned.startsWith("-")) {
            "invalid DOGE amount"
        }
        require(unsigned.matches(Regex("""[0-9]+(\.[0-9]{1,8})?"""))) { "invalid DOGE amount" }
        val parts = unsigned.split('.')
        require(parts.size <= 2) { "invalid DOGE amount" }
        val whole = parts[0].toLongOrNull() ?: error("invalid DOGE amount")
        val frac = if (parts.size == 2) parts[1].padEnd(8, '0') else "00000000"
        val koinu = try {
            Math.addExact(Math.multiplyExact(whole, KOINU_PER_DOGE), frac.toLong())
        } catch (_: ArithmeticException) {
            throw IllegalArgumentException("amount overflow")
        }
        require(koinu <= MAX_MONEY_KOINU) { "amount is outside the valid money range" }
        return if (negative) -koinu else koinu
    }

    fun formatDoge(koinu: Long): String {
        val sign = if (koinu < 0) "-" else ""
        val abs = if (koinu == Long.MIN_VALUE) Long.MAX_VALUE else kotlin.math.abs(koinu)
        val whole = abs / KOINU_PER_DOGE
        val frac = abs % KOINU_PER_DOGE
        return if (frac == 0L) {
            "$sign$whole"
        } else {
            val fracText = frac.toString().padStart(8, '0').trimEnd('0')
            "$sign$whole.$fracText"
        }
    }

    fun estimateSize(inputCount: Int, outputCount: Int): Int =
        CoinSelection.estimateSize(inputCount, outputCount)

    fun feeForSize(sizeBytes: Int): Long {
        require(sizeBytes >= 0) { "fee overflow" }
        val rated = try {
            Math.multiplyExact(sizeBytes.toLong(), FEE_KOINU_PER_BYTE)
        } catch (_: ArithmeticException) {
            throw IllegalArgumentException("fee overflow")
        }
        return maxOf(MIN_TX_FEE_KOINU, rated)
    }

    fun estimateFee(inputCount: Int, outputCount: Int): Long =
        feeForSize(estimateSize(inputCount, outputCount))

    fun requireFeeWithinCap(feeKoinu: Long) {
        require(feeKoinu >= 0 && feeKoinu <= MAX_TX_FEE_KOINU) {
            "Transaction fee exceeds the 100 DOGE maximum."
        }
    }

    fun requireMoneyRange(koinu: Long) {
        require(koinu >= 0 && koinu <= MAX_MONEY_KOINU) { "amount is outside the valid money range" }
    }

    fun add(lhs: Long, rhs: Long): Long =
        try {
            Math.addExact(lhs, rhs)
        } catch (_: ArithmeticException) {
            throw IllegalArgumentException("amount overflow")
        }

    fun subtract(lhs: Long, rhs: Long): Long =
        try {
            Math.subtractExact(lhs, rhs)
        } catch (_: ArithmeticException) {
            throw IllegalArgumentException("amount overflow")
        }

    fun multiply(lhs: Long, rhs: Long): Long =
        try {
            Math.multiplyExact(lhs, rhs)
        } catch (_: ArithmeticException) {
            throw IllegalArgumentException("amount overflow")
        }

    fun isHighFee(feeKoinu: Long, sizeBytes: Int): Boolean {
        if (feeKoinu >= HIGH_TX_FEE_KOINU) return true
        if (sizeBytes <= 0) return feeKoinu > 0
        val feePerKb = multiply(feeKoinu, 1_000L) / sizeBytes
        return feePerKb > HIGH_TX_FEE_PER_KB
    }
}
