package app.dogewallet.core

import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

data class Utxo(
    val txid: String,
    val vout: Int,
    val valueKoinu: Long,
    val scriptPubKeyHex: String? = null,
)

data class TxOutput(
    val valueKoinu: Long,
    val scriptPubKey: ByteArray,
)

data class UnsignedInput(
    val txid: String,
    val vout: Int,
    val valueKoinu: Long,
    val scriptPubKey: ByteArray,
)

data class SignedTransaction(
    val rawHex: String,
    val txid: String,
    val feeKoinu: Long,
    val sizeBytes: Int,
)

object DogecoinTransaction {
    const val SIGHASH_ALL: Int = 1

    fun buildAndSign(
        inputs: List<UnsignedInput>,
        outputs: List<TxOutput>,
        privateKey: ByteArray,
        publicKeyCompressed: ByteArray,
    ): SignedTransaction {
        require(inputs.isNotEmpty()) { "transaction needs at least one input" }
        require(outputs.isNotEmpty()) { "transaction needs at least one output" }
        val scriptSigs = inputs.map { input ->
            val sighash = signatureHash(inputs, outputs, inputIndex = inputs.indexOf(input))
            val der = Secp256k1.signDigest(privateKey, sighash)
            check(Secp256k1.verifyDigest(publicKeyCompressed, sighash, der)) { "signature failed to verify" }
            scriptSig(der, publicKeyCompressed)
        }
        val raw = serialize(inputs, outputs, scriptSigs)
        val txid = Hex.encode(Hashes.hash256(raw).reversedArray())
        val fee = inputs.sumOf { it.valueKoinu } - outputs.sumOf { it.valueKoinu }
        return SignedTransaction(Hex.encode(raw), txid, fee, raw.size)
    }

    fun signatureHash(
        inputs: List<UnsignedInput>,
        outputs: List<TxOutput>,
        inputIndex: Int,
    ): ByteArray {
        val preimage = ByteArrayOutputStream()
        writeInt32(preimage, 1)
        writeVarInt(preimage, inputs.size.toLong())
        inputs.forEachIndexed { i, input ->
            preimage.write(Hex.decode(input.txid).reversedArray())
            writeInt32(preimage, input.vout)
            if (i == inputIndex) {
                writeVarInt(preimage, input.scriptPubKey.size.toLong())
                preimage.write(input.scriptPubKey)
            } else {
                writeVarInt(preimage, 0)
            }
            writeInt32(preimage, 0xffffffff.toInt())
        }
        writeVarInt(preimage, outputs.size.toLong())
        outputs.forEach { output ->
            writeInt64(preimage, output.valueKoinu)
            writeVarInt(preimage, output.scriptPubKey.size.toLong())
            preimage.write(output.scriptPubKey)
        }
        writeInt32(preimage, 0)
        writeInt32(preimage, SIGHASH_ALL)
        return Hashes.hash256(preimage.toByteArray())
    }

    fun serialize(
        inputs: List<UnsignedInput>,
        outputs: List<TxOutput>,
        scriptSigs: List<ByteArray>,
    ): ByteArray {
        val out = ByteArrayOutputStream()
        writeInt32(out, 1)
        writeVarInt(out, inputs.size.toLong())
        inputs.forEachIndexed { i, input ->
            out.write(Hex.decode(input.txid).reversedArray())
            writeInt32(out, input.vout)
            writeVarInt(out, scriptSigs[i].size.toLong())
            out.write(scriptSigs[i])
            writeInt32(out, 0xffffffff.toInt())
        }
        writeVarInt(out, outputs.size.toLong())
        outputs.forEach { output ->
            writeInt64(out, output.valueKoinu)
            writeVarInt(out, output.scriptPubKey.size.toLong())
            out.write(output.scriptPubKey)
        }
        writeInt32(out, 0)
        return out.toByteArray()
    }

    fun scriptSig(derSignature: ByteArray, publicKeyCompressed: ByteArray): ByteArray {
        val sigWithHashType = derSignature + byteArrayOf(SIGHASH_ALL.toByte())
        val out = ByteArrayOutputStream()
        writeVarInt(out, sigWithHashType.size.toLong())
        out.write(sigWithHashType)
        writeVarInt(out, publicKeyCompressed.size.toLong())
        out.write(publicKeyCompressed)
        return out.toByteArray()
    }

    fun writeVarInt(out: ByteArrayOutputStream, value: Long) {
        when {
            value < 0xfd -> out.write(value.toInt())
            value <= 0xffff -> {
                out.write(0xfd)
                out.write(ByteBuffer.allocate(2).order(ByteOrder.LITTLE_ENDIAN).putShort(value.toShort()).array())
            }
            value <= 0xffffffffL -> {
                out.write(0xfe)
                writeInt32(out, value.toInt())
            }
            else -> {
                out.write(0xff)
                writeInt64(out, value)
            }
        }
    }

    private fun writeInt32(out: ByteArrayOutputStream, value: Int) {
        out.write(ByteBuffer.allocate(4).order(ByteOrder.LITTLE_ENDIAN).putInt(value).array())
    }

    private fun writeInt64(out: ByteArrayOutputStream, value: Long) {
        out.write(ByteBuffer.allocate(8).order(ByteOrder.LITTLE_ENDIAN).putLong(value).array())
    }
}
