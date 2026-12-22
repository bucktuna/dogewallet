package app.dogewallet.core

data class WalletAccount(
    val mnemonic: String,
    val network: DogecoinNetwork,
    val derivationPath: String,
    val privateKey: ByteArray,
    val publicKeyCompressed: ByteArray,
    val address: String,
    val wif: String,
) {
    fun wipe() {
        privateKey.fill(0)
    }
}

object WalletFactory {
    fun createNew(): String = Bip39.generateMnemonic()

    fun accountFromMnemonic(mnemonic: String, network: DogecoinNetwork): WalletAccount {
        val normalized = Bip39.normalize(mnemonic)
        require(Bip39.validate(normalized)) { "invalid recovery phrase" }
        val seed = Bip39.mnemonicToSeed(normalized)
        val key = Bip32.derivePath(seed, network.derivationPath)
        seed.fill(0)
        val pub = Secp256k1.publicKeyCompressed(key.privateKey)
        return WalletAccount(
            mnemonic = normalized,
            network = network,
            derivationPath = network.derivationPath,
            privateKey = key.privateKey,
            publicKeyCompressed = pub,
            address = DogecoinAddress.p2pkh(pub, network),
            wif = DogecoinAddress.wif(key.privateKey, network),
        )
    }
}
