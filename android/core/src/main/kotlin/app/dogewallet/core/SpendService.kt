package app.dogewallet.core

data class SendPreview(
    val recipient: String,
    val amountKoinu: Long,
    val feeKoinu: Long,
    val changeKoinu: Long,
    val sendMax: Boolean,
    val plan: SpendPlan,
)

object SpendService {
    fun preview(
        account: WalletAccount,
        utxos: List<Utxo>,
        recipient: String,
        amountKoinu: Long?,
        sendMax: Boolean,
    ): SendPreview {
        val decoded = DogecoinAddress.decode(recipient, account.network)
        val recipientScript = DogecoinAddress.p2pkhScript(decoded.hash160)
        val changeScript = DogecoinAddress.p2pkhScript(Hashes.hash160(account.publicKeyCompressed))
        val plan = CoinSelection.plan(utxos, amountKoinu, sendMax, recipientScript, changeScript)
        return SendPreview(recipient, plan.amountKoinu, plan.feeKoinu, plan.changeKoinu, sendMax, plan)
    }

    fun sign(account: WalletAccount, preview: SendPreview): SignedTransaction {
        val decoded = DogecoinAddress.decode(preview.recipient, account.network)
        val recipientScript = DogecoinAddress.p2pkhScript(decoded.hash160)
        val changeHash = Hashes.hash160(account.publicKeyCompressed)
        val changeScript = DogecoinAddress.p2pkhScript(changeHash)
        val outputs = CoinSelection.outputs(preview.plan, recipientScript, changeScript)
        val inputs = preview.plan.selected.map { utxo ->
            UnsignedInput(
                txid = utxo.txid,
                vout = utxo.vout,
                valueKoinu = utxo.valueKoinu,
                scriptPubKey = changeScript,
            )
        }
        return DogecoinTransaction.buildAndSign(
            inputs = inputs,
            outputs = outputs,
            privateKey = account.privateKey,
            publicKeyCompressed = account.publicKeyCompressed,
        )
    }
}
