package app.dogewallet.core

data class SpendPlan(
    val selected: List<Utxo>,
    val amountKoinu: Long,
    val feeKoinu: Long,
    val changeKoinu: Long,
    val sendMax: Boolean,
) {
    val totalIn: Long get() = selected.fold(0L) { sum, utxo -> Amount.add(sum, utxo.valueKoinu) }
}

object CoinSelection {
    const val P2PKH_INPUT_SIZE_BYTES = 148
    const val P2PKH_OUTPUT_SIZE_BYTES = 34
    const val MARGINAL_P2PKH_INPUT_COST_KOINU = P2PKH_INPUT_SIZE_BYTES * Amount.FEE_KOINU_PER_BYTE

    /** Bitcoin/Dogecoin CompactSize length for a count. */
    fun varIntSize(count: Int): Int {
        val n = count.toLong()
        return when {
            n < 253L -> 1
            n <= 0xFFFFL -> 3
            n <= 0xFFFF_FFFFL -> 5
            else -> 9
        }
    }

    fun estimateSize(inputCount: Int, outputCount: Int): Int =
        4 + varIntSize(inputCount) + varIntSize(outputCount) + 4 +
            inputCount * P2PKH_INPUT_SIZE_BYTES +
            outputCount * P2PKH_OUTPUT_SIZE_BYTES

    fun requireUniqueOutpoints(utxos: List<Utxo>) {
        val seen = HashSet<Pair<String, Int>>()
        for (utxo in utxos) {
            validateUtxo(utxo)
            val key = utxo.txid.lowercase() to utxo.vout
            require(seen.add(key)) { "duplicate outpoint ${key.first}:${key.second}" }
        }
    }

    fun validateUtxo(utxo: Utxo) {
        Outpoint.requireValid(utxo.txid, utxo.vout)
        Amount.requireMoneyRange(utxo.valueKoinu)
    }

    fun plan(
        utxos: List<Utxo>,
        amountKoinu: Long?,
        sendMax: Boolean,
        recipientScript: ByteArray,
        changeScript: ByteArray,
    ): SpendPlan {
        require(utxos.isNotEmpty()) { "no spendable funds" }
        requireUniqueOutpoints(utxos)
        val economical = utxos.filter { it.valueKoinu > MARGINAL_P2PKH_INPUT_COST_KOINU }
        if (economical.isEmpty()) error("insufficient funds")
        val sorted = economical.sortedByDescending { it.valueKoinu }
        if (sendMax) {
            val feeOneOut = Amount.estimateFee(sorted.size, 1)
            var total = 0L
            for (utxo in sorted) {
                total = Amount.add(total, utxo.valueKoinu)
                Amount.requireMoneyRange(total)
            }
            val send = Amount.subtract(total, feeOneOut)
            Amount.requireMoneyRange(send)
            require(send >= Amount.DUST_KOINU) { "balance is too small to cover the network fee" }
            Amount.requireFeeWithinCap(feeOneOut)
            return SpendPlan(sorted, send, feeOneOut, 0, true)
        }
        val amount = amountKoinu ?: error("amount required")
        Amount.requireMoneyRange(amount)
        require(amount >= Amount.DUST_KOINU) { "amount is below the 0.01 DOGE dust limit" }

        val selected = mutableListOf<Utxo>()
        var gathered = 0L
        for (utxo in sorted) {
            selected.add(utxo)
            gathered = Amount.add(gathered, utxo.valueKoinu)
            Amount.requireMoneyRange(gathered)
            val feeWithChange = Amount.estimateFee(selected.size, 2)
            val feeWithoutChange = Amount.estimateFee(selected.size, 1)
            val change = Amount.subtract(Amount.subtract(gathered, amount), feeWithChange)
            if (change >= Amount.DUST_KOINU) {
                Amount.requireMoneyRange(change)
                Amount.requireFeeWithinCap(feeWithChange)
                return SpendPlan(selected.toList(), amount, feeWithChange, change, false)
            }
            val needed = Amount.add(amount, feeWithoutChange)
            if (gathered >= needed) {
                val leftover = Amount.subtract(gathered, needed)
                val fee = Amount.add(feeWithoutChange, leftover)
                // Discard sub-dust leftover into the fee, matching Dogecoin Core.
                Amount.requireFeeWithinCap(fee)
                return SpendPlan(selected.toList(), amount, fee, 0, false)
            }
        }
        error("insufficient funds")
    }

    fun outputs(
        plan: SpendPlan,
        recipientScript: ByteArray,
        changeScript: ByteArray,
    ): List<TxOutput> {
        Amount.requireMoneyRange(plan.amountKoinu)
        Amount.requireMoneyRange(plan.changeKoinu)
        val outputs = mutableListOf(TxOutput(plan.amountKoinu, recipientScript))
        if (plan.changeKoinu >= Amount.DUST_KOINU) {
            outputs.add(TxOutput(plan.changeKoinu, changeScript))
        }
        return outputs
    }
}
