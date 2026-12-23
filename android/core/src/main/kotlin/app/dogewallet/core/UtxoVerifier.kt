package app.dogewallet.core

object UtxoVerifier {
    fun expectedP2PKHScript(account: WalletAccount): ByteArray =
        DogecoinAddress.p2pkhScript(Hashes.hash160(account.publicKeyCompressed))

    fun verifyReportedScript(utxo: Utxo, expectedScript: ByteArray) {
        val reported = utxo.scriptPubKeyHex?.trim().orEmpty()
        if (reported.isEmpty()) return
        val decoded = try {
            Hex.decode(reported)
        } catch (_: Exception) {
            error("The API returned an invalid UTXO script.")
        }
        require(decoded.contentEquals(expectedScript)) { "A UTXO script does not match this wallet." }
    }

    fun verify(utxo: Utxo, rawHex: String, expectedScript: ByteArray) {
        CoinSelection.validateUtxo(utxo)
        verifyReportedScript(utxo, expectedScript)
        val parsed = try {
            TransactionParser.parse(rawHex)
        } catch (_: Exception) {
            error("A previous transaction could not be parsed.")
        }
        require(parsed.txid.equals(utxo.txid.trim(), ignoreCase = true)) {
            "A previous transaction hash does not match the UTXO."
        }
        require(utxo.vout >= 0 && utxo.vout < parsed.outputs.size) {
            "A UTXO output index is out of range."
        }
        val output = parsed.outputs[utxo.vout]
        require(output.valueKoinu == utxo.valueKoinu) {
            "A UTXO value does not match the previous transaction."
        }
        require(output.scriptPubKey.contentEquals(expectedScript)) {
            "A UTXO script does not match this wallet."
        }
    }

    fun verifySelected(
        utxos: List<Utxo>,
        expectedScript: ByteArray,
        fetchRawHex: (String) -> String,
    ): Map<String, String> {
        val cache = mutableMapOf<String, String>()
        for (utxo in utxos) {
            verifyReportedScript(utxo, expectedScript)
            val key = utxo.txid.trim().lowercase()
            val rawHex = cache.getOrPut(key) {
                try {
                    fetchRawHex(key)
                } catch (e: Exception) {
                    throw IllegalStateException("Could not fetch a previous transaction for verification.", e)
                }
            }
            verify(utxo, rawHex, expectedScript)
        }
        return cache
    }
}
