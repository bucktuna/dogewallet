import Foundation

public struct WalletAccount {
    public var mnemonic: String
    public var network: DogecoinNetwork
    public var derivationPath: String
    public var privateKey: Data
    public var publicKeyCompressed: Data
    public var address: String
    public var wif: String

    public mutating func wipe() {
        privateKey.resetBytes(in: 0..<privateKey.count)
        privateKey = Data()
    }
}

public enum WalletFactory {
    public static func createNew() throws -> String {
        try Bip39.generateMnemonic()
    }

    public static func account(from mnemonic: String, network: DogecoinNetwork) throws -> WalletAccount {
        let normalized = Bip39.normalize(mnemonic)
        guard Bip39.validate(normalized) else { throw WalletError.invalidMnemonic }
        var seed = try Bip39.mnemonicToSeed(normalized)
        defer { seed.resetBytes(in: 0..<seed.count) }
        let key = try Bip32.derivePath(seed: seed, path: network.derivationPath)
        let pub = try Secp256k1.publicKeyCompressed(key.privateKey)
        return WalletAccount(
            mnemonic: normalized,
            network: network,
            derivationPath: network.derivationPath,
            privateKey: key.privateKey,
            publicKeyCompressed: pub,
            address: DogecoinAddress.p2pkh(publicKeyCompressed: pub, network: network),
            wif: DogecoinAddress.wif(privateKey: key.privateKey, network: network)
        )
    }
}

public struct SendPreview: Equatable {
    public var recipient: String
    public var amountKoinu: Int64
    public var feeKoinu: Int64
    public var changeKoinu: Int64
    public var sendMax: Bool
    public var plan: SpendPlan
}

public enum SpendService {
    public static func preview(
        account: WalletAccount,
        utxos: [UTXO],
        recipient: String,
        amountKoinu: Int64?,
        sendMax: Bool
    ) throws -> SendPreview {
        let decoded = try DogecoinAddress.decode(recipient, expected: account.network)
        _ = DogecoinAddress.outputScript(decoded)
        let plan = try CoinSelection.plan(utxos: utxos, amountKoinu: amountKoinu, sendMax: sendMax)
        return SendPreview(
            recipient: recipient,
            amountKoinu: plan.amountKoinu,
            feeKoinu: plan.feeKoinu,
            changeKoinu: plan.changeKoinu,
            sendMax: sendMax,
            plan: plan
        )
    }

    public static func sign(account: WalletAccount, preview: SendPreview) throws -> SignedTransaction {
        let decoded = try DogecoinAddress.decode(preview.recipient, expected: account.network)
        let recipientScript = DogecoinAddress.outputScript(decoded)
        let changeScript = DogecoinAddress.p2pkhScript(hash160: Hashes.hash160(account.publicKeyCompressed))
        let outputs = CoinSelection.outputs(plan: preview.plan, recipientScript: recipientScript, changeScript: changeScript)
        let inputs = preview.plan.selected.map {
            UnsignedInput(txid: $0.txid, vout: $0.vout, valueKoinu: $0.valueKoinu, scriptPubKey: changeScript)
        }
        return try DogecoinTransaction.buildAndSign(
            inputs: inputs,
            outputs: outputs,
            privateKey: account.privateKey,
            publicKeyCompressed: account.publicKeyCompressed
        )
    }
}
