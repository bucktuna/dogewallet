package app.dogewallet.core

import app.dogewallet.core.network.BlockCypherClient
import app.dogewallet.core.network.EsploraClient
import app.dogewallet.core.network.HttpRedirectPolicy
import app.dogewallet.core.network.HttpTransport
import app.dogewallet.core.network.WalletBalance
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.math.BigInteger
import java.nio.file.Files
import java.nio.file.Path

class Round2AuditTest {
    private val mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"

    @Test
    fun walletBalanceTotalUsesCheckedAddition() {
        assertEquals(150L, WalletBalance(100, 50).totalKoinu)
        assertThrows(IllegalArgumentException::class.java) {
            WalletBalance(Long.MAX_VALUE, 1).totalKoinu
        }
    }

    @Test
    fun spendServiceRejectsPreviewFeeMismatch() {
        val account = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        val preview = SpendService.preview(
            account,
            listOf(Utxo("11".repeat(32), 0, 5_000_000_000L)),
            account.address,
            1_000_000_000L,
            false,
        )
        val signed = SpendService.sign(account, preview)
        assertEquals(preview.feeKoinu, signed.feeKoinu)

        val mismatched = preview.copy(feeKoinu = preview.feeKoinu + 1)
        val error = assertThrows(IllegalArgumentException::class.java) {
            SpendService.sign(account, mismatched)
        }
        assertTrue(error.message!!.contains("preview"))
    }

    @Test
    fun httpRedirectsAreDisabledAndTreatedAsErrors() {
        assertFalse(HttpRedirectPolicy.FOLLOW_REDIRECTS)
        assertTrue(HttpRedirectPolicy.isRedirect(301))
        assertTrue(HttpRedirectPolicy.isRedirect(302))
        assertTrue(HttpRedirectPolicy.isRedirect(307))
        assertFalse(HttpRedirectPolicy.isSuccess(302))
        assertTrue(HttpRedirectPolicy.isSuccess(200))
    }

    @Test
    fun rawTransactionFetchRejectsInvalidTxid() {
        val transport = RecordingTransport()
        val esplora = EsploraClient("https://example.com", transport)
        val blockcypher = BlockCypherClient("https://api.blockcypher.com/v1/doge/main", transport)
        assertThrows(IllegalArgumentException::class.java) { esplora.getRawTransactionHex("../etc/passwd") }
        assertThrows(IllegalArgumentException::class.java) { blockcypher.getRawTransactionHex("abcd") }
        assertTrue(transport.requested.isEmpty())
    }

    @Test
    fun signDigestRejectsInvalidPrivateKeys() {
        val digest = ByteArray(32) { 0x11 }
        assertThrows(IllegalArgumentException::class.java) {
            Secp256k1.signDigest(ByteArray(31) { 1 }, digest)
        }
        assertThrows(IllegalArgumentException::class.java) {
            Secp256k1.signDigest(ByteArray(32), digest)
        }
        val order = ByteArray(32) { 0xff.toByte() }
        assertThrows(IllegalArgumentException::class.java) {
            Secp256k1.signDigest(order, digest)
        }
        val account = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        val der = Secp256k1.signDigest(account.privateKey, digest)
        assertTrue(Secp256k1.verifyDigest(account.publicKeyCompressed, digest, der))
        assertTrue(BigInteger(1, account.privateKey) < Secp256k1.domain.n)
    }

    @Test
    fun bip32RejectsNegativeIndex() {
        val seed = Bip39.mnemonicToSeed(mnemonic)
        try {
            assertThrows(IllegalArgumentException::class.java) {
                Bip32.derivePath(seed, "m/-1")
            }
            Bip32.derivePath(seed, "m/44'/3'/0'/0/0").wipe()
        } finally {
            seed.fill(0)
        }
    }

    @Test
    fun hash160LengthIsRequiredForOutputScripts() {
        assertThrows(IllegalArgumentException::class.java) {
            DogecoinAddress.p2pkhScript(ByteArray(19))
        }
        assertThrows(IllegalArgumentException::class.java) {
            DogecoinAddress.p2shScript(ByteArray(21))
        }
        assertEquals(25, DogecoinAddress.p2pkhScript(ByteArray(20)).size)
        assertEquals(23, DogecoinAddress.p2shScript(ByteArray(20)).size)
    }

    @Test
    fun base58ChecksumMismatchIsRejected() {
        val address = "DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC"
        Base58.decodeCheck(address)
        val mutated = address.dropLast(1) + if (address.last() == 'C') 'D' else 'C'
        assertThrows(IllegalArgumentException::class.java) { Base58.decodeCheck(mutated) }
    }

    @Test
    fun transactionParserRejectsSegWitMarkerAndOversizedScripts() {
        assertThrows(Exception::class.java) {
            TransactionParser.parse("01000000000100")
        }
        val oversized = "0100000001" + "11".repeat(32) + "00000000" + "fd1127"
        assertThrows(Exception::class.java) {
            TransactionParser.parse(oversized)
        }
        assertEquals(10_000, TransactionParser.MAX_SCRIPT_SIZE)
    }

    @Test
    fun dataExtractionRulesExcludeBackupAndDeviceTransfer() {
        val xml = Files.readString(resolveAppXml())
        assertTrue(xml.contains("<cloud-backup>"))
        assertTrue(xml.contains("<device-transfer>"))
        assertTrue(xml.contains("domain=\"root\""))
        assertTrue(xml.contains("domain=\"sharedpref\""))
        assertTrue(xml.contains("domain=\"file\""))
        assertTrue(xml.contains("domain=\"database\""))
        val manifest = Files.readString(resolveManifest())
        assertTrue(manifest.contains("android:dataExtractionRules=\"@xml/data_extraction_rules\""))
        assertTrue(manifest.contains("android:allowBackup=\"false\""))
    }

    private fun resolveAppXml(): Path {
        val candidates = listOf(
            Path.of("app/src/main/res/xml/data_extraction_rules.xml"),
            Path.of("../app/src/main/res/xml/data_extraction_rules.xml"),
            Path.of("../../app/src/main/res/xml/data_extraction_rules.xml"),
        )
        return candidates.first { Files.exists(it) }
    }

    private fun resolveManifest(): Path {
        val candidates = listOf(
            Path.of("app/src/main/AndroidManifest.xml"),
            Path.of("../app/src/main/AndroidManifest.xml"),
            Path.of("../../app/src/main/AndroidManifest.xml"),
        )
        return candidates.first { Files.exists(it) }
    }

    private class RecordingTransport : HttpTransport {
        val requested = mutableListOf<String>()
        override fun get(url: String): String {
            requested.add(url)
            error("transport should not be called for an invalid txid: $url")
        }
        override fun post(url: String, body: String, contentType: String): String = get(url)
    }
}
