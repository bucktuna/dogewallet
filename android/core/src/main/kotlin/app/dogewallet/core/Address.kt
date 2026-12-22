package app.dogewallet.core

import java.net.URLDecoder
import java.nio.charset.StandardCharsets

enum class AddressType {
    P2PKH,
    P2SH,
}

data class DecodedAddress(
    val network: DogecoinNetwork,
    val hash160: ByteArray,
    val address: String,
    val type: AddressType,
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
        val (network, type) = when (version) {
            DogecoinNetwork.MAINNET.p2pkhVersion -> DogecoinNetwork.MAINNET to AddressType.P2PKH
            DogecoinNetwork.MAINNET.p2shVersion -> DogecoinNetwork.MAINNET to AddressType.P2SH
            DogecoinNetwork.TESTNET.p2pkhVersion -> DogecoinNetwork.TESTNET to AddressType.P2PKH
            DogecoinNetwork.TESTNET.p2shVersion -> DogecoinNetwork.TESTNET to AddressType.P2SH
            else -> error("unsupported Dogecoin address version")
        }
        if (expected != null) {
            require(network == expected) { "address is for ${network.displayName}, not ${expected.displayName}" }
        }
        return DecodedAddress(network, payload.copyOfRange(1, 21), address.trim(), type)
    }

    fun isValid(address: String, network: DogecoinNetwork): Boolean =
        try {
            decode(address, network)
            true
        } catch (_: Exception) {
            false
        }

    fun parsePaymentUri(raw: String, network: DogecoinNetwork): Pair<String, Long?> {
        var text = raw.replace("\uFEFF", "").replace("\r", "").replace("\n", "").trim()
        val lower = text.lowercase()
        text = when {
            lower.startsWith("dogecoin:") -> text.substring("dogecoin:".length)
            lower.startsWith("doge:") -> text.substring("doge:".length)
            else -> text
        }
        while (text.startsWith("/")) {
            text = text.drop(1)
        }
        text = text.trim()
        val address = text.substringBefore('?').trim().trimEnd('/')
        decode(address, network)
        var amount: Long? = null
        val query = text.substringAfter('?', missingDelimiterValue = "")
        if (query.isNotEmpty()) {
            query.split('&').forEach { pair ->
                if (pair.isBlank()) return@forEach
                val key = decodeQuery(pair.substringBefore('=')).trim()
                val value = decodeQuery(pair.substringAfter('=', missingDelimiterValue = "")).trim()
                val required = key.startsWith("req-", ignoreCase = true)
                val name = if (required) key.drop(4) else key
                when {
                    name.equals("amount", ignoreCase = true) && value.isNotBlank() -> {
                        amount = Amount.parseDoge(value)
                    }
                    name.equals("label", ignoreCase = true) || name.equals("message", ignoreCase = true) -> Unit
                    required -> error("unsupported payment parameter")
                }
            }
        }
        return address to amount
    }

    fun paymentUri(address: String): String = "dogecoin:$address"

    fun outputScript(decoded: DecodedAddress): ByteArray =
        when (decoded.type) {
            AddressType.P2PKH -> p2pkhScript(decoded.hash160)
            AddressType.P2SH -> p2shScript(decoded.hash160)
        }

    fun p2pkhScript(hash160: ByteArray): ByteArray {
        require(hash160.size == 20)
        return byteArrayOf(0x76, 0xa9.toByte(), 0x14) + hash160 + byteArrayOf(0x88.toByte(), 0xac.toByte())
    }

    fun p2shScript(hash160: ByteArray): ByteArray {
        require(hash160.size == 20)
        return byteArrayOf(0xa9.toByte(), 0x14) + hash160 + byteArrayOf(0x87.toByte())
    }

    private fun decodeQuery(value: String): String =
        try {
            URLDecoder.decode(value, StandardCharsets.UTF_8)
        } catch (_: Exception) {
            value
        }
}
