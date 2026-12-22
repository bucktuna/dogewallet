package app.dogewallet.core

data class SpendPlan(
    val selected: List<Utxo>,
    val amountKoinu: Long,
    val feeKoinu: Long,
    val changeKoinu: Long,
    val sendMax: Boolean,
) {
    val totalIn: Long get() = selected.sumOf { it.valueKoinu }
}

object CoinSelection {
    fun plan(
        utxos: List<Utxo>,
        amountKoinu: Long?,
        sendMax: Boolean,
        recipientScript: ByteArray,
        changeScript: ByteArray,
    ): SpendPlan {
        require(utxos.isNotEmpty()) { "no spendable funds" }
        val sorted = utxos.sortedByDescending { it.valueKoinu }
        if (sendMax) {
            val feeOneOut = Amount.estimateFee(sorted.size, 1)
            val total = sorted.sumOf { it.valueKoinu }
            val send = total - feeOneOut
            require(send >= Amount.DUST_KOINU) { "balance is too small to cover the network fee" }
            return SpendPlan(sorted, send, feeOneOut, 0, true)
        }
        val amount = amountKoinu ?: error("amount required")
        require(amount >= Amount.DUST_KOINU) { "amount is below the 0.01 DOGE dust limit" }

        val selected = mutableListOf<Utxo>()
        var gathered = 0L
        for (utxo in sorted) {
            selected.add(utxo)
            gathered += utxo.valueKoinu
            val feeWithChange = Amount.estimateFee(selected.size, 2)
            val feeWithoutChange = Amount.estimateFee(selected.size, 1)
            val change = gathered - amount - feeWithChange
            if (change >= Amount.DUST_KOINU) {
                return SpendPlan(selected.toList(), amount, feeWithChange, change, false)
            }
            if (gathered >= amount + feeWithoutChange) {
                val leftover = gathered - amount - feeWithoutChange
                // Discard sub-dust leftover into the fee, matching Dogecoin Core.
                return SpendPlan(selected.toList(), amount, feeWithoutChange + leftover, 0, false)
            }
        }
        error("insufficient funds")
    }

    fun outputs(
        plan: SpendPlan,
        recipientScript: ByteArray,
        changeScript: ByteArray,
    ): List<TxOutput> {
        val outputs = mutableListOf(TxOutput(plan.amountKoinu, recipientScript))
        if (plan.changeKoinu >= Amount.DUST_KOINU) {
            outputs.add(TxOutput(plan.changeKoinu, changeScript))
        }
        return outputs
    }
}
