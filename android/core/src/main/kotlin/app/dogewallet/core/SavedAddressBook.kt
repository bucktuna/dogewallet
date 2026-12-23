package app.dogewallet.core

import com.google.gson.JsonArray
import com.google.gson.JsonObject
import com.google.gson.JsonParser

data class SavedAddress(
    val address: String,
    val label: String,
    val network: DogecoinNetwork,
)

/**
 * Local address-book rules: validate Dogecoin addresses, trim/cap labels,
 * and deduplicate by address so a re-save updates the label.
 */
object SavedAddressBook {
    const val MAX_LABEL_LENGTH = 24

    fun normalizeLabel(raw: String): String {
        val trimmed = raw.trim()
        require(trimmed.isNotEmpty()) { "Enter a short label." }
        require(trimmed.none { it.code < 0x20 || it.code == 0x7F }) { "Label contains invalid characters." }
        return if (trimmed.length <= MAX_LABEL_LENGTH) trimmed else trimmed.take(MAX_LABEL_LENGTH)
    }

    fun normalizeAddress(raw: String, network: DogecoinNetwork): String =
        DogecoinAddress.decode(raw, network).address

    fun upsert(
        existing: List<SavedAddress>,
        address: String,
        label: String,
        network: DogecoinNetwork,
    ): List<SavedAddress> {
        val normalizedAddress = normalizeAddress(address, network)
        val normalizedLabel = normalizeLabel(label)
        val without = existing.filterNot {
            it.network == network && it.address == normalizedAddress
        }
        return without + SavedAddress(normalizedAddress, normalizedLabel, network)
    }

    fun remove(
        existing: List<SavedAddress>,
        address: String,
        network: DogecoinNetwork,
    ): List<SavedAddress> {
        val trimmed = address.trim()
        return existing.filterNot { it.network == network && it.address == trimmed }
    }

    fun forNetwork(existing: List<SavedAddress>, network: DogecoinNetwork): List<SavedAddress> =
        existing.filter { it.network == network }

    fun find(
        existing: List<SavedAddress>,
        address: String,
        network: DogecoinNetwork,
    ): SavedAddress? {
        val trimmed = address.trim()
        return existing.firstOrNull { it.network == network && it.address == trimmed }
    }

    fun encode(entries: List<SavedAddress>): String {
        val array = JsonArray()
        for (entry in entries) {
            array.add(
                JsonObject().apply {
                    addProperty("address", entry.address)
                    addProperty("label", entry.label)
                    addProperty("network", if (entry.network.isTestnet) "testnet" else "mainnet")
                },
            )
        }
        return array.toString()
    }

    fun decode(raw: String?): List<SavedAddress> {
        if (raw.isNullOrBlank()) return emptyList()
        return try {
            val parsed = JsonParser.parseString(raw)
            if (!parsed.isJsonArray) return emptyList()
            parsed.asJsonArray.mapNotNull { element ->
                if (!element.isJsonObject) return@mapNotNull null
                val obj = element.asJsonObject
                val address = obj.get("address")?.asString ?: return@mapNotNull null
                val label = obj.get("label")?.asString ?: return@mapNotNull null
                val network = if (obj.get("network")?.asString == "testnet") {
                    DogecoinNetwork.TESTNET
                } else {
                    DogecoinNetwork.MAINNET
                }
                runCatching {
                    SavedAddress(
                        address = normalizeAddress(address, network),
                        label = normalizeLabel(label),
                        network = network,
                    )
                }.getOrNull()
            }.fold(emptyList()) { acc, entry ->
                upsert(acc, entry.address, entry.label, entry.network)
            }
        } catch (_: Exception) {
            emptyList()
        }
    }
}
