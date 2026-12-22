import Foundation

public struct SpendPlan: Equatable {
    public var selected: [UTXO]
    public var amountKoinu: Int64
    public var feeKoinu: Int64
    public var changeKoinu: Int64
    public var sendMax: Bool

    public var totalIn: Int64 { selected.reduce(0) { $0 + $1.valueKoinu } }
}

public enum CoinSelection {
    public static func plan(
        utxos: [UTXO],
        amountKoinu: Int64?,
        sendMax: Bool
    ) throws -> SpendPlan {
        guard !utxos.isEmpty else { throw WalletError.insufficientFunds }
        let sorted = utxos.sorted { $0.valueKoinu > $1.valueKoinu }
        if sendMax {
            let fee = Amount.estimateFee(inputCount: sorted.count, outputCount: 1)
            let total = sorted.reduce(Int64(0)) { $0 + $1.valueKoinu }
            let send = total - fee
            guard send >= Amount.dustKoinu else { throw WalletError.insufficientFunds }
            return SpendPlan(selected: sorted, amountKoinu: send, feeKoinu: fee, changeKoinu: 0, sendMax: true)
        }
        guard let amount = amountKoinu else { throw WalletError.invalidAmount }
        guard amount >= Amount.dustKoinu else { throw WalletError.dustAmount }

        var selected: [UTXO] = []
        var gathered: Int64 = 0
        for utxo in sorted {
            selected.append(utxo)
            gathered += utxo.valueKoinu
            let feeWithChange = Amount.estimateFee(inputCount: selected.count, outputCount: 2)
            let feeWithoutChange = Amount.estimateFee(inputCount: selected.count, outputCount: 1)
            let change = gathered - amount - feeWithChange
            if change >= Amount.dustKoinu {
                return SpendPlan(selected: selected, amountKoinu: amount, feeKoinu: feeWithChange, changeKoinu: change, sendMax: false)
            }
            if gathered >= amount + feeWithoutChange {
                let leftover = gathered - amount - feeWithoutChange
                return SpendPlan(selected: selected, amountKoinu: amount, feeKoinu: feeWithoutChange + leftover, changeKoinu: 0, sendMax: false)
            }
        }
        throw WalletError.insufficientFunds
    }

    public static func outputs(plan: SpendPlan, recipientScript: Data, changeScript: Data) -> [TxOutput] {
        var outputs = [TxOutput(valueKoinu: plan.amountKoinu, scriptPubKey: recipientScript)]
        if plan.changeKoinu >= Amount.dustKoinu {
            outputs.append(TxOutput(valueKoinu: plan.changeKoinu, scriptPubKey: changeScript))
        }
        return outputs
    }
}
