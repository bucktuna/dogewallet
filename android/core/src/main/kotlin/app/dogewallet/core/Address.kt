package app.dogewallet.core

data class DecodedAddress(
    val network: DogecoinNetwork,
    val hash160: ByteArray,
    val address: String,
)

object DogecoinAddress {
    fun p2pkh(publicKeyCompressed: ByteArray, network: DogecoinNetwork): String {
        val payload = byteArrayOf(network.p2pkhVersion.toByte()) + Hashes.hash160(publicKeyCompressed)
        return Base58.encodeCheck(payload)
    }

    fun wif(privateKey: ByteArray, network: DogecoinNetwork): String {
        val payload = byteArrayOf(network.wifVersion.toByte()) + privateKey + byteArrayOf(0x01)
        return Base58.encodeCheck(payload)
    }

    fun decode(address: String, expected: DogecoinNetwork? = null): DecodedAddress {
        val payload = Base58.decodeCheck(address.trim())
        require(payload.size == 21) { "address payload must be 21 bytes" }
        val version = payload[0].toInt() and 0xff
        val network = when (version) {
            DogecoinNetwork.MAINNET.p2pkhVersion -> DogecoinNetwork.MAINNET
            DogecoinNetwork.TESTNET.p2pkhVersion -> DogecoinNetwork.TESTNET
            else -> error("unsupported Dogecoin address version")
        }
        if (expected != null) {
            require(network == expected) { "address is for ${network.displayName}, not ${expected.displayName}" }
        }
        return DecodedAddress(network, payload.copyOfRange(1, 21), address.trim())
    }

    fun isValid(address: String, network: DogecoinNetwork): Boolean =
        try {
            decode(address, network)
            true
        } catch (_: Exception) {
            false
        }

    fun parsePaymentUri(raw: String, network: DogecoinNetwork): Pair<String, Long?> {
        val text = raw.trim()
        val withoutScheme = if (text.startsWith("dogecoin:", ignoreCase = true)) {
            text.substringAfter(':')
        } else {
            text
        }
        val address = withoutScheme.substringBefore('?').trim()
        decode(address, network)
        var amount: Long? = null
        val query = withoutScheme.substringAfter('?', missingDelimiterValue = "")
        if (query.isNotEmpty()) {
            query.split('&').forEach { pair ->
                val key = pair.substringBefore('=')
                val value = pair.substringAfter('=', missingDelimiterValue = "")
                if (key.equals("amount", ignoreCase = true) && value.isNotBlank()) {
                    amount = Amount.parseDoge(value)
                }
            }
        }
        return address to amount
    }

    fun paymentUri(address: String): String = "dogecoin:$address"

    fun p2pkhScript(hash160: ByteArray): ByteArray {
        require(hash160.size == 20)
        return byteArrayOf(0x76, 0xa9.toByte(), 0x14) + hash160 + byteArrayOf(0x88.toByte(), 0xac.toByte())
    }
}
