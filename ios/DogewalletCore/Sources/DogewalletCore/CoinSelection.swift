import Foundation

public struct SpendPlan: Equatable {
    public let selected: [UTXO]
    public let amountKoinu: Int64
    public let feeKoinu: Int64
    public let changeKoinu: Int64
    public let sendMax: Bool

    public init(
        selected: [UTXO],
        amountKoinu: Int64,
        feeKoinu: Int64,
        changeKoinu: Int64,
        sendMax: Bool
    ) {
        self.selected = selected
        self.amountKoinu = amountKoinu
        self.feeKoinu = feeKoinu
        self.changeKoinu = changeKoinu
        self.sendMax = sendMax
    }

    public var totalIn: Int64 {
        (try? selected.reduce(Int64(0)) { try Amount.add($0, $1.valueKoinu) }) ?? 0
    }
}

public enum CoinSelection {
    public static let p2pkhInputSizeBytes = 148
    public static let p2pkhOutputSizeBytes = 34
    public static let marginalP2PKHInputCostKoinu = Int64(p2pkhInputSizeBytes) * Amount.feeKoinuPerByte

    /// Bitcoin/Dogecoin CompactSize length for a count.
    public static func varIntSize(_ count: Int) -> Int {
        if count < 253 { return 1 }
        if count <= 0xFFFF { return 3 }
        if count <= 0xFFFF_FFFF { return 5 }
        return 9
    }

    public static func estimateSize(inputCount: Int, outputCount: Int) -> Int {
        4 + varIntSize(inputCount) + varIntSize(outputCount) + 4
            + inputCount * p2pkhInputSizeBytes
            + outputCount * p2pkhOutputSizeBytes
    }

    public static func requireUniqueOutpoints(_ utxos: [UTXO]) throws {
        var seen = Set<String>()
        for utxo in utxos {
            try validateUtxo(utxo)
            let key = "\(utxo.txid.lowercased()):\(utxo.vout)"
            guard seen.insert(key).inserted else { throw WalletError.duplicateOutpoint }
        }
    }

    public static func validateUtxo(_ utxo: UTXO) throws {
        try Outpoint.validate(txid: utxo.txid, vout: utxo.vout)
        try Amount.requireMoneyRange(utxo.valueKoinu)
    }

    public static func plan(
        utxos: [UTXO],
        amountKoinu: Int64?,
        sendMax: Bool
    ) throws -> SpendPlan {
        guard !utxos.isEmpty else { throw WalletError.insufficientFunds }
        try requireUniqueOutpoints(utxos)
        let economical = utxos.filter { $0.valueKoinu > marginalP2PKHInputCostKoinu }
        guard !economical.isEmpty else { throw WalletError.insufficientFunds }
        let sorted = economical.sorted { $0.valueKoinu > $1.valueKoinu }
        if sendMax {
            let fee = try Amount.estimateFee(inputCount: sorted.count, outputCount: 1)
            var total: Int64 = 0
            for utxo in sorted {
                total = try Amount.add(total, utxo.valueKoinu)
                try Amount.requireMoneyRange(total)
            }
            let send = try Amount.subtract(total, fee)
            try Amount.requireMoneyRange(send)
            guard send >= Amount.dustKoinu else { throw WalletError.insufficientFunds }
            try Amount.requireFeeWithinCap(fee)
            return SpendPlan(selected: sorted, amountKoinu: send, feeKoinu: fee, changeKoinu: 0, sendMax: true)
        }
        guard let amount = amountKoinu else { throw WalletError.invalidAmount }
        try Amount.requireMoneyRange(amount)
        guard amount >= Amount.dustKoinu else { throw WalletError.dustAmount }

        var selected: [UTXO] = []
        var gathered: Int64 = 0
        for utxo in sorted {
            selected.append(utxo)
            gathered = try Amount.add(gathered, utxo.valueKoinu)
            try Amount.requireMoneyRange(gathered)
            let feeWithChange = try Amount.estimateFee(inputCount: selected.count, outputCount: 2)
            let feeWithoutChange = try Amount.estimateFee(inputCount: selected.count, outputCount: 1)
            let change = try Amount.subtract(try Amount.subtract(gathered, amount), feeWithChange)
            if change >= Amount.dustKoinu {
                try Amount.requireMoneyRange(change)
                try Amount.requireFeeWithinCap(feeWithChange)
                return SpendPlan(selected: selected, amountKoinu: amount, feeKoinu: feeWithChange, changeKoinu: change, sendMax: false)
            }
            let needed = try Amount.add(amount, feeWithoutChange)
            if gathered >= needed {
                let leftover = try Amount.subtract(gathered, needed)
                let fee = try Amount.add(feeWithoutChange, leftover)
                try Amount.requireFeeWithinCap(fee)
                return SpendPlan(selected: selected, amountKoinu: amount, feeKoinu: fee, changeKoinu: 0, sendMax: false)
            }
        }
        throw WalletError.insufficientFunds
    }

    public static func outputs(plan: SpendPlan, recipientScript: Data, changeScript: Data) throws -> [TxOutput] {
        try Amount.requireMoneyRange(plan.amountKoinu)
        try Amount.requireMoneyRange(plan.changeKoinu)
        var outputs = [TxOutput(valueKoinu: plan.amountKoinu, scriptPubKey: recipientScript)]
        if plan.changeKoinu >= Amount.dustKoinu {
            outputs.append(TxOutput(valueKoinu: plan.changeKoinu, scriptPubKey: changeScript))
        }
        return outputs
    }
}
