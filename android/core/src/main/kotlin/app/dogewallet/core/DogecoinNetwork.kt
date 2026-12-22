package app.dogewallet.core

enum class DogecoinNetwork(
    val displayName: String,
    val coinType: Int,
    val derivationPath: String,
    val p2pkhVersion: Int,
    val p2shVersion: Int,
    val wifVersion: Int,
    val defaultApiBaseUrl: String,
) {
    MAINNET(
        displayName = "Mainnet",
        coinType = 3,
        derivationPath = "m/44'/3'/0'/0/0",
        p2pkhVersion = 0x1e,
        p2shVersion = 0x16,
        wifVersion = 0x9e,
        defaultApiBaseUrl = "https://api.blockcypher.com/v1/doge/main",
    ),
    TESTNET(
        displayName = "Testnet",
        coinType = 1,
        derivationPath = "m/44'/1'/0'/0/0",
        p2pkhVersion = 0x71,
        p2shVersion = 0xc4,
        wifVersion = 0xf1,
        defaultApiBaseUrl = "https://doge-electrs-testnet-demo.qed.me",
    );

    val isTestnet: Boolean get() = this == TESTNET
}
