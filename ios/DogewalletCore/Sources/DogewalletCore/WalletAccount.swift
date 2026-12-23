import Foundation

public struct WalletAccount: CustomStringConvertible, CustomDebugStringConvertible {
    public var mnemonic: String
    public var network: DogecoinNetwork
    public var derivationPath: String
    public let privateKeyBytes: SecureBytes
    public var publicKeyCompressed: Data
    public var address: String

    public var privateKey: Data { privateKeyBytes.copyData() }

    public var wif: String {
        DogecoinAddress.wif(privateKey: privateKey, network: network)
    }

    public init(
        mnemonic: String,
        network: DogecoinNetwork,
        derivationPath: String,
        privateKey: Data,
        publicKeyCompressed: Data,
        address: String
    ) {
        self.mnemonic = mnemonic
        self.network = network
        self.derivationPath = derivationPath
        self.privateKeyBytes = SecureBytes(copying: privateKey)
        self.publicKeyCompressed = publicKeyCompressed
        self.address = address
    }

    public func wipe() {
        privateKeyBytes.wipe()
    }

    public var description: String {
        "WalletAccount(network: \(network), address: \(address))"
    }

    public var debugDescription: String { description }
}

public enum WalletFactory {
    public static func createNew() throws -> String {
        try Bip39.generateMnemonic()
    }

    public static func derivationPath(
        network: DogecoinNetwork,
        change: UInt32 = 0,
        addressIndex: UInt32 = 0
    ) throws -> String {
        try requireUnhardened(change)
        try requireUnhardened(addressIndex)
        guard change == 0 || change == 1 else { throw WalletError.invalidDerivationIndex }
        return "m/44'/\(network.coinType)'/0'/\(change)/\(addressIndex)"
    }

    public static func account(
        from mnemonic: String,
        network: DogecoinNetwork,
        change: UInt32 = 0,
        addressIndex: UInt32 = 0
    ) throws -> WalletAccount {
        let normalized = Bip39.normalize(mnemonic)
        guard Bip39.validate(normalized) else { throw WalletError.invalidMnemonic }
        let path = try derivationPath(network: network, change: change, addressIndex: addressIndex)
        var seed = try Bip39.mnemonicToSeed(normalized)
        defer { seed.wipe() }
        var key = try Bip32.derivePath(seed: seed, path: path)
        defer { key.wipe() }
        let pub = try Secp256k1.publicKeyCompressed(key.privateKey)
        return WalletAccount(
            mnemonic: normalized,
            network: network,
            derivationPath: path,
            privateKey: key.privateKey,
            publicKeyCompressed: pub,
            address: DogecoinAddress.p2pkh(publicKeyCompressed: pub, network: network)
        )
    }

    private static func requireUnhardened(_ index: UInt32) throws {
        guard index < Bip32.hardened else { throw WalletError.invalidDerivationIndex }
    }
}

public struct SendPreview: Equatable {
    public let recipient: String
    public let amountKoinu: Int64
    public let feeKoinu: Int64
    public let changeKoinu: Int64
    public let sendMax: Bool
    public let plan: SpendPlan
    public let highFeeWarning: Bool
    public let verifiedPrevTxHex: [String: String]

    public init(
        recipient: String,
        amountKoinu: Int64,
        feeKoinu: Int64,
        changeKoinu: Int64,
        sendMax: Bool,
        plan: SpendPlan,
        highFeeWarning: Bool,
        verifiedPrevTxHex: [String: String] = [:]
    ) {
        self.recipient = recipient
        self.amountKoinu = amountKoinu
        self.feeKoinu = feeKoinu
        self.changeKoinu = changeKoinu
        self.sendMax = sendMax
        self.plan = plan
        self.highFeeWarning = highFeeWarning
        self.verifiedPrevTxHex = verifiedPrevTxHex
    }

    public func spentKoinu(walletAddress: String) -> Int64 {
        if recipient == walletAddress { return feeKoinu }
        return (try? Amount.add(amountKoinu, feeKoinu)) ?? amountKoinu
    }

    public func attachingVerifiedPrevTxHex(_ hexes: [String: String]) -> SendPreview {
        SendPreview(
            recipient: recipient,
            amountKoinu: amountKoinu,
            feeKoinu: feeKoinu,
            changeKoinu: changeKoinu,
            sendMax: sendMax,
            plan: plan,
            highFeeWarning: highFeeWarning,
            verifiedPrevTxHex: hexes
        )
    }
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
        _ = try DogecoinAddress.outputScript(decoded)
        let plan = try CoinSelection.plan(utxos: utxos, amountKoinu: amountKoinu, sendMax: sendMax)
        try Amount.requireFeeWithinCap(plan.feeKoinu)
        let outputCount = plan.changeKoinu >= Amount.dustKoinu ? 2 : 1
        let size = Amount.estimateSize(inputCount: plan.selected.count, outputCount: outputCount)
        return SendPreview(
            recipient: recipient,
            amountKoinu: plan.amountKoinu,
            feeKoinu: plan.feeKoinu,
            changeKoinu: plan.changeKoinu,
            sendMax: sendMax,
            plan: plan,
            highFeeWarning: Amount.isHighFee(feeKoinu: plan.feeKoinu, sizeBytes: size)
        )
    }

    public static func sign(account: WalletAccount, preview: SendPreview) throws -> SignedTransaction {
        let decoded = try DogecoinAddress.decode(preview.recipient, expected: account.network)
        let recipientScript = try DogecoinAddress.outputScript(decoded)
        let changeScript = try DogecoinAddress.p2pkhScript(hash160: Hashes.hash160(account.publicKeyCompressed))
        try CoinSelection.requireUniqueOutpoints(preview.plan.selected)
        let outputs = try CoinSelection.outputs(plan: preview.plan, recipientScript: recipientScript, changeScript: changeScript)
        let inputs = preview.plan.selected.map {
            UnsignedInput(txid: $0.txid.lowercased(), vout: $0.vout, valueKoinu: $0.valueKoinu, scriptPubKey: changeScript)
        }
        var privateKey = account.privateKey
        defer { privateKey.wipe() }
        let signed = try DogecoinTransaction.buildAndSign(
            inputs: inputs,
            outputs: outputs,
            privateKey: privateKey,
            publicKeyCompressed: account.publicKeyCompressed
        )
        try Amount.requireFeeWithinCap(signed.feeKoinu)
        guard signed.feeKoinu == preview.feeKoinu else { throw WalletError.previewFeeMismatch }
        return signed
    }
}
