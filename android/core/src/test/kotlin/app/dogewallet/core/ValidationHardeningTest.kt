package app.dogewallet.core

import app.dogewallet.core.network.EsploraClient
import app.dogewallet.core.network.HttpTransport
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.math.BigInteger

class ValidationHardeningTest {
    private val mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
    private val txid = "11".repeat(32)
    private val script = ByteArray(25) { 0x51 }

    @Test
    fun maxMoneyExceededRejected() {
        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("10000000000.00000001") }
        assertThrows(IllegalArgumentException::class.java) { Amount.requireMoneyRange(Amount.MAX_MONEY_KOINU + 1) }
        assertThrows(IllegalArgumentException::class.java) {
            CoinSelection.plan(
                listOf(Utxo(txid, 0, Amount.MAX_MONEY_KOINU + 1)),
                1_000_000_000L,
                false,
                script,
                script,
            )
        }
        assertEquals(Amount.MAX_MONEY_KOINU, Amount.parseDoge("10000000000"))
    }

    @Test
    fun negativeVoutRejectedWithoutCrashing() {
        assertThrows(IllegalArgumentException::class.java) { Outpoint.requireValid(txid, -1) }
        assertThrows(IllegalArgumentException::class.java) {
            CoinSelection.plan(listOf(Utxo(txid, -1, 2_000_000_000L)), 1_000_000_000L, false, script, script)
        }
        val account = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        val changeScript = DogecoinAddress.p2pkhScript(Hashes.hash160(account.publicKeyCompressed))
        assertThrows(IllegalArgumentException::class.java) {
            DogecoinTransaction.buildAndSign(
                listOf(UnsignedInput(txid, -1, 2_000_000_000L, changeScript)),
                listOf(TxOutput(1_000_000_000L, changeScript)),
                account.privateKey,
                account.publicKeyCompressed,
            )
        }
    }

    @Test
    fun non32ByteTxidRejected() {
        assertThrows(IllegalArgumentException::class.java) { Outpoint.requireValid("11".repeat(31), 0) }
        assertThrows(IllegalArgumentException::class.java) { Outpoint.requireValid("zz".repeat(32), 0) }
        assertThrows(IllegalArgumentException::class.java) {
            CoinSelection.plan(listOf(Utxo("abcd", 0, 2_000_000_000L)), 1_000_000_000L, false, script, script)
        }
    }

    @Test
    fun overflowInAmountParsingAndUtxoSumRejected() {
        assertThrows(IllegalArgumentException::class.java) { Amount.parseDoge("92233720369") }
        assertThrows(IllegalArgumentException::class.java) { Amount.add(Long.MAX_VALUE, 1) }
        assertThrows(IllegalArgumentException::class.java) {
            CoinSelection.plan(
                listOf(
                    Utxo("11".repeat(32), 0, 600_000_000_000_000_000L),
                    Utxo("22".repeat(32), 1, 600_000_000_000_000_000L),
                ),
                null,
                true,
                script,
                script,
            )
        }
    }

    @Test
    fun strictJsonRejectsFloatAndBoolForKoinuAndVout() {
        assertUtxoRejected("""[{"txid":"$txid","vout":1.9,"value":100000000}]""")
        assertUtxoRejected("""[{"txid":"$txid","vout":0,"value":true}]""")
        assertUtxoRejected("""[{"txid":"$txid","vout":0,"value":1.9}]""")
        val client = EsploraClient("https://example.com", StubTransport("""[{"txid":"$txid","vout":0,"value":100000000,"status":{"confirmed":true}}]"""))
        val utxos = client.getUtxos("DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC")
        assertEquals(1, utxos.size)
        assertEquals(100_000_000L, utxos[0].valueKoinu)
    }

    @Test
    fun verifyDigestRejectsNon32ByteDigestAndHighS() {
        val account = WalletFactory.accountFromMnemonic(mnemonic, DogecoinNetwork.MAINNET)
        val digest = ByteArray(32) { 0x11 }
        val der = Secp256k1.signDigest(account.privateKey, digest)
        assertTrue(Secp256k1.verifyDigest(account.publicKeyCompressed, digest, der))
        assertFalse(Secp256k1.verifyDigest(account.publicKeyCompressed, ByteArray(31) { 0x11 }, der))
        val highS = highSSignature(der)
        assertFalse(Secp256k1.verifyDigest(account.publicKeyCompressed, digest, highS))
    }

    private fun assertUtxoRejected(json: String) {
        val client = EsploraClient("https://example.com", StubTransport(json))
        assertThrows(Exception::class.java) {
            client.getUtxos("DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC")
        }
    }

    private fun highSSignature(der: ByteArray): ByteArray {
        val (r, s) = decodeDer(der)
        val high = Secp256k1.domain.n.subtract(s)
        return Secp256k1.derEncode(r, high)
    }

    private fun decodeDer(der: ByteArray): Pair<BigInteger, BigInteger> {
        val seq = org.bouncycastle.asn1.ASN1Sequence.getInstance(der)
        val r = org.bouncycastle.asn1.ASN1Integer.getInstance(seq.getObjectAt(0)).positiveValue
        val s = org.bouncycastle.asn1.ASN1Integer.getInstance(seq.getObjectAt(1)).positiveValue
        return r to s
    }

    private class StubTransport(private val body: String) : HttpTransport {
        override fun get(url: String): String = body
        override fun post(url: String, body: String, contentType: String): String = this.body
    }
}
