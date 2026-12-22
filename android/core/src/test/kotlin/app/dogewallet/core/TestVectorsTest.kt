package app.dogewallet.core

import com.google.gson.JsonParser
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.nio.file.Files
import java.nio.file.Path

class TestVectorsTest {
    private val vectors = loadVectors()

    @Test
    fun bip39SeedMatchesVector() {
        val mnemonic = vectors.string("mnemonic")
        assertTrue(Bip39.validate(mnemonic))
        assertEquals(vectors.string("entropy_hex"), Hex.encode(Bip39.mnemonicToEntropy(mnemonic)))
        assertEquals(
            vectors.string("seed_hex"),
            Hex.encode(Bip39.mnemonicToSeed(mnemonic, vectors.string("passphrase"))),
        )
        assertEquals(mnemonic, Bip39.entropyToMnemonic(Hex.decode(vectors.string("entropy_hex"))))
    }

    @Test
    fun mainnetDerivationMatchesVector() {
        assertNetwork("mainnet", DogecoinNetwork.MAINNET)
    }

    @Test
    fun testnetDerivationMatchesVector() {
        assertNetwork("testnet", DogecoinNetwork.TESTNET)
    }

    @Test
    fun amountParsingIsExact() {
        assertEquals(100_000_000L, Amount.parseDoge("1"))
        assertEquals(1L, Amount.parseDoge("0.00000001"))
        assertEquals(1_000_000L, Amount.parseDoge("0.01"))
        assertEquals("1.5", Amount.formatDoge(150_000_000L))
        assertEquals("0.00000001", Amount.formatDoge(1L))
    }

    @Test
    fun addressValidationRejectsWrongNetwork() {
        val main = vectors.obj("mainnet").string("address")
        val test = vectors.obj("testnet").string("address")
        assertTrue(DogecoinAddress.isValid(main, DogecoinNetwork.MAINNET))
        assertTrue(DogecoinAddress.isValid(test, DogecoinNetwork.TESTNET))
        assertTrue(!DogecoinAddress.isValid(main, DogecoinNetwork.TESTNET))
        assertTrue(!DogecoinAddress.isValid(test, DogecoinNetwork.MAINNET))
        assertTrue(!DogecoinAddress.isValid(main.dropLast(1) + "1", DogecoinNetwork.MAINNET))
    }

    @Test
    fun sendParserAcceptsBareAddressAndBip21Uri() {
        val main = vectors.obj("mainnet").string("address")
        val bare = DogecoinAddress.parsePaymentUri(main, DogecoinNetwork.MAINNET)
        assertEquals(main, bare.first)
        assertEquals(null, bare.second)

        val uri = DogecoinAddress.parsePaymentUri("dogecoin:$main?amount=1.25", DogecoinNetwork.MAINNET)
        assertEquals(main, uri.first)
        assertEquals(125_000_000L, uri.second)
    }

    @Test
    fun sendParserAcceptsCoreAndWalletQrFormats() {
        val main = vectors.obj("mainnet").string("address")
        val slashes = DogecoinAddress.parsePaymentUri("dogecoin://$main", DogecoinNetwork.MAINNET)
        assertEquals(main, slashes.first)
        assertEquals(null, slashes.second)

        val core = DogecoinAddress.parsePaymentUri(
            "  dogecoin:$main?amount=1000.00&label=TipJar&message=Thanks%20from%20Core\n",
            DogecoinNetwork.MAINNET,
        )
        assertEquals(main, core.first)
        assertEquals(100_000_000_000L, core.second)

        val legacy = DogecoinAddress.parsePaymentUri("doge://$main?amount=1.5&label=Jar", DogecoinNetwork.MAINNET)
        assertEquals(main, legacy.first)
        assertEquals(150_000_000L, legacy.second)
    }

    @Test
    fun p2shAddressesDecodeAndBuildOutputScripts() {
        val hash = Hex.decode("b3c525e11ae170eed4d54b62130f920c0cf66585")
        val main = DogecoinAddress.decode("A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD", DogecoinNetwork.MAINNET)
        assertEquals(AddressType.P2SH, main.type)
        assertTrue(hash.contentEquals(main.hash160))
        assertEquals("a914b3c525e11ae170eed4d54b62130f920c0cf6658587", Hex.encode(DogecoinAddress.outputScript(main)))
        assertTrue(DogecoinAddress.isValid("A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD", DogecoinNetwork.MAINNET))
        assertTrue(!DogecoinAddress.isValid("A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD", DogecoinNetwork.TESTNET))

        val test = DogecoinAddress.decode("2N9dm7hhD35kNdYgMLG66D3L4WJSBTJ8NKG", DogecoinNetwork.TESTNET)
        assertEquals(AddressType.P2SH, test.type)
        assertTrue(hash.contentEquals(test.hash160))
        val parsed = DogecoinAddress.parsePaymentUri(
            "dogecoin://A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD?amount=2",
            DogecoinNetwork.MAINNET,
        )
        assertEquals("A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD", parsed.first)
        assertEquals(200_000_000L, parsed.second)
    }

    @Test
    fun spendServicePaysP2shRecipient() {
        val account = WalletFactory.accountFromMnemonic(vectors.string("mnemonic"), DogecoinNetwork.MAINNET)
        val recipient = "A8ponoq5Vh7vL8RH5G8dqDyAzXc3iQD2CD"
        val preview = SpendService.preview(
            account = account,
            utxos = listOf(Utxo(txid = "11".repeat(32), vout = 0, valueKoinu = 5_000_000_000L)),
            recipient = recipient,
            amountKoinu = 1_000_000_000L,
            sendMax = false,
        )
        val signed = SpendService.sign(account, preview)
        val decoded = DogecoinAddress.decode(recipient, DogecoinNetwork.MAINNET)
        assertTrue(signed.rawHex.contains(Hex.encode(DogecoinAddress.outputScript(decoded))))
    }

    private fun assertNetwork(name: String, network: DogecoinNetwork) {
        val node = vectors.obj(name)
        val account = WalletFactory.accountFromMnemonic(vectors.string("mnemonic"), network)
        assertEquals(node.string("derivation_path"), account.derivationPath)
        assertEquals(node.string("private_key_hex"), Hex.encode(account.privateKey))
        assertEquals(node.string("public_key_compressed_hex"), Hex.encode(account.publicKeyCompressed))
        assertEquals(node.string("wif"), account.wif)
        assertEquals(node.string("address"), account.address)

        val tx = node.obj("signed_transaction")
        val senderScript = DogecoinAddress.p2pkhScript(Hex.decode(node.string("hash160_hex")))
        val recipient = DogecoinAddress.decode(tx.string("recipient_address"), network)
        val recipientScript = DogecoinAddress.p2pkhScript(recipient.hash160)
        val inputs = listOf(
            UnsignedInput(
                txid = tx.string("prev_txid"),
                vout = tx.int("prev_vout"),
                valueKoinu = tx.long("prev_value_koinu"),
                scriptPubKey = senderScript,
            )
        )
        val outputs = listOf(
            TxOutput(tx.long("amount_koinu"), recipientScript),
            TxOutput(tx.long("change_koinu"), senderScript),
        )
        val sighash = DogecoinTransaction.signatureHash(inputs, outputs, 0)
        assertEquals(tx.string("sighash_hex"), Hex.encode(sighash))
        val der = Secp256k1.signDigest(account.privateKey, sighash)
        assertEquals(tx.string("signature_der_hex"), Hex.encode(der))
        assertTrue(Secp256k1.verifyDigest(account.publicKeyCompressed, sighash, der))

        val signed = DogecoinTransaction.buildAndSign(inputs, outputs, account.privateKey, account.publicKeyCompressed)
        assertEquals(tx.string("raw_hex"), signed.rawHex)
        assertEquals(tx.string("txid"), signed.txid)
        assertEquals(tx.int("size_bytes"), signed.sizeBytes)
    }

    companion object {
        fun loadVectors(): JsonNode {
            val path = System.getProperty("dogewallet.testVectors")
                ?: Path.of("").toAbsolutePath().resolve("../../spec/test-vectors.json").normalize().toString()
            val text = Files.readString(Path.of(path))
            return JsonNode(JsonParser.parseString(text).asJsonObject)
        }
    }
}

class JsonNode(private val obj: com.google.gson.JsonObject) {
    fun string(key: String) = obj.get(key).asString
    fun int(key: String) = obj.get(key).asInt
    fun long(key: String) = obj.get(key).asLong
    fun obj(key: String) = JsonNode(obj.getAsJsonObject(key))
}
