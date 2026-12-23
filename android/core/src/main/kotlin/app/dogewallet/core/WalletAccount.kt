package app.dogewallet.core

class WalletAccount(
    val mnemonic: String,
    val network: DogecoinNetwork,
    val derivationPath: String,
    val privateKey: ByteArray,
    val publicKeyCompressed: ByteArray,
    val address: String,
) {
    val wif: String
        get() = DogecoinAddress.wif(privateKey, network)

    fun wipe() {
        privateKey.fill(0)
    }

    override fun toString(): String = "WalletAccount(network=$network, address=$address)"
}

object WalletFactory {
    fun createNew(): String = Bip39.generateMnemonic()

    fun derivationPath(
        network: DogecoinNetwork,
        change: UInt = 0u,
        addressIndex: UInt = 0u,
    ): String {
        requireUnhardened(change)
        requireUnhardened(addressIndex)
        require(change == 0u || change == 1u) { "BIP44 change or address index is invalid." }
        return "m/44'/${network.coinType}'/0'/$change/$addressIndex"
    }

    fun accountFromMnemonic(
        mnemonic: String,
        network: DogecoinNetwork,
        change: UInt = 0u,
        addressIndex: UInt = 0u,
    ): WalletAccount {
        val normalized = Bip39.normalize(mnemonic)
        require(Bip39.validate(normalized)) { "invalid recovery phrase" }
        val path = derivationPath(network, change, addressIndex)
        val seed = Bip39.mnemonicToSeed(normalized)
        var key: HDKey? = null
        var privateKey: ByteArray? = null
        try {
            key = Bip32.derivePath(seed, path)
            privateKey = key.privateKey.copyOf()
            val pub = Secp256k1.publicKeyCompressed(privateKey)
            val account = WalletAccount(
                mnemonic = normalized,
                network = network,
                derivationPath = path,
                privateKey = privateKey,
                publicKeyCompressed = pub,
                address = DogecoinAddress.p2pkh(pub, network),
            )
            privateKey = null
            return account
        } finally {
            seed.fill(0)
            key?.wipe()
            privateKey?.fill(0)
        }
    }

    private fun requireUnhardened(index: UInt) {
        require(index < 0x80000000u) { "BIP44 change or address index is invalid." }
    }
}
