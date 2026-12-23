package app.dogewallet.core

data class SendPreview(
    val recipient: String,
    val amountKoinu: Long,
    val feeKoinu: Long,
    val changeKoinu: Long,
    val sendMax: Boolean,
    val plan: SpendPlan,
    val highFeeWarning: Boolean,
    val verifiedPrevTxHex: Map<String, String> = emptyMap(),
) {
    fun spentKoinu(walletAddress: String): Long =
        if (recipient == walletAddress) feeKoinu else Amount.add(amountKoinu, feeKoinu)
}

object SpendService {
    fun preview(
        account: WalletAccount,
        utxos: List<Utxo>,
        recipient: String,
        amountKoinu: Long?,
        sendMax: Boolean,
    ): SendPreview {
        val decoded = DogecoinAddress.decode(recipient, account.network)
        val recipientScript = DogecoinAddress.outputScript(decoded)
        val changeScript = DogecoinAddress.p2pkhScript(Hashes.hash160(account.publicKeyCompressed))
        val plan = CoinSelection.plan(utxos, amountKoinu, sendMax, recipientScript, changeScript)
        Amount.requireFeeWithinCap(plan.feeKoinu)
        val outputCount = if (plan.changeKoinu >= Amount.DUST_KOINU) 2 else 1
        val size = Amount.estimateSize(plan.selected.size, outputCount)
        return SendPreview(
            recipient,
            plan.amountKoinu,
            plan.feeKoinu,
            plan.changeKoinu,
            sendMax,
            plan,
            Amount.isHighFee(plan.feeKoinu, size),
        )
    }

    fun sign(account: WalletAccount, preview: SendPreview): SignedTransaction {
        val decoded = DogecoinAddress.decode(preview.recipient, account.network)
        val recipientScript = DogecoinAddress.outputScript(decoded)
        val changeHash = Hashes.hash160(account.publicKeyCompressed)
        val changeScript = DogecoinAddress.p2pkhScript(changeHash)
        CoinSelection.requireUniqueOutpoints(preview.plan.selected)
        val outputs = CoinSelection.outputs(preview.plan, recipientScript, changeScript)
        val inputs = preview.plan.selected.map { utxo ->
            UnsignedInput(
                txid = utxo.txid.lowercase(),
                vout = utxo.vout,
                valueKoinu = utxo.valueKoinu,
                scriptPubKey = changeScript.copyOf(),
            )
        }
        val signed = DogecoinTransaction.buildAndSign(
            inputs = inputs,
            outputs = outputs,
            privateKey = account.privateKey,
            publicKeyCompressed = account.publicKeyCompressed,
        )
        Amount.requireFeeWithinCap(signed.feeKoinu)
        require(signed.feeKoinu == preview.feeKoinu) { "signed fee does not match the preview" }
        return signed
    }
}
