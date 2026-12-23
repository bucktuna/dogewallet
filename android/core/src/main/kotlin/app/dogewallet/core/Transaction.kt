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
        requireNonEmpty(inputs, outputs)
        requireUniqueInputs(inputs)
        validateMoney(inputs, outputs)
        val isolated = inputs.map { input ->
            input.copy(
                txid = input.txid.lowercase(),
                scriptPubKey = input.scriptPubKey.copyOf(),
            )
        }
        val scriptSigs = isolated.mapIndexed { index, _ ->
            val sighash = signatureHash(isolated, outputs, inputIndex = index)
            val der = Secp256k1.signDigest(privateKey, sighash)
            check(Secp256k1.verifyDigest(publicKeyCompressed, sighash, der)) { "signature failed to verify" }
            scriptSig(der, publicKeyCompressed)
        }
        val raw = serialize(isolated, outputs, scriptSigs)
        val txid = Hex.encode(Hashes.hash256(raw).reversedArray())
        var totalIn = 0L
        for (input in inputs) {
            totalIn = Amount.add(totalIn, input.valueKoinu)
            Amount.requireMoneyRange(totalIn)
        }
        var totalOut = 0L
        for (output in outputs) {
            totalOut = Amount.add(totalOut, output.valueKoinu)
            Amount.requireMoneyRange(totalOut)
        }
        val fee = Amount.subtract(totalIn, totalOut)
        Amount.requireFeeWithinCap(fee)
        return SignedTransaction(Hex.encode(raw), txid, fee, raw.size)
    }

    fun signatureHash(
        inputs: List<UnsignedInput>,
        outputs: List<TxOutput>,
        inputIndex: Int,
    ): ByteArray {
        requireNonEmpty(inputs, outputs)
        validateMoney(inputs, outputs)
        val preimage = ByteArrayOutputStream()
        writeInt32(preimage, 1)
        writeVarInt(preimage, inputs.size.toLong())
        inputs.forEachIndexed { i, input ->
            Outpoint.requireValid(input.txid, input.vout)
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
            Amount.requireMoneyRange(output.valueKoinu)
            writeInt64(preimage, output.valueKoinu)
            writeVarInt(preimage, output.scriptPubKey.size.toLong())
            preimage.write(output.scriptPubKey)
        }
        writeInt32(preimage, 0)
        writeInt32(preimage, SIGHASH_ALL)
        return Hashes.hash256(preimage.toByteArray())
    }

    fun requireUniqueInputs(inputs: List<UnsignedInput>) {
        val seen = HashSet<Pair<String, Int>>()
        for (input in inputs) {
            Outpoint.requireValid(input.txid, input.vout)
            Amount.requireMoneyRange(input.valueKoinu)
            val key = input.txid.lowercase() to input.vout
            require(seen.add(key)) { "duplicate outpoint ${key.first}:${key.second}" }
        }
    }

    fun validateMoney(inputs: List<UnsignedInput>, outputs: List<TxOutput>) {
        inputs.forEach { Amount.requireMoneyRange(it.valueKoinu) }
        outputs.forEach { output ->
            require(output.valueKoinu > 0) { "transaction output amount must be positive" }
            require(output.scriptPubKey.isNotEmpty()) { "transaction output script is empty" }
            Amount.requireMoneyRange(output.valueKoinu)
        }
    }

    fun serialize(
        inputs: List<UnsignedInput>,
        outputs: List<TxOutput>,
        scriptSigs: List<ByteArray>,
    ): ByteArray {
        requireNonEmpty(inputs, outputs)
        validateMoney(inputs, outputs)
        requireUniqueInputs(inputs)
        val out = ByteArrayOutputStream()
        writeInt32(out, 1)
        writeVarInt(out, inputs.size.toLong())
        inputs.forEachIndexed { i, input ->
            Outpoint.requireValid(input.txid, input.vout)
            out.write(Hex.decode(input.txid).reversedArray())
            writeInt32(out, input.vout)
            writeVarInt(out, scriptSigs[i].size.toLong())
            out.write(scriptSigs[i])
            writeInt32(out, 0xffffffff.toInt())
        }
        writeVarInt(out, outputs.size.toLong())
        outputs.forEach { output ->
            Amount.requireMoneyRange(output.valueKoinu)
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
        writePushData(out, sigWithHashType)
        writePushData(out, publicKeyCompressed)
        return out.toByteArray()
    }

    /** Canonical Bitcoin/Dogecoin Script push of [bytes]. */
    fun writePushData(out: ByteArrayOutputStream, bytes: ByteArray) {
        when {
            bytes.isEmpty() -> out.write(0x00)
            bytes.size <= 75 -> {
                out.write(bytes.size)
                out.write(bytes)
            }
            bytes.size <= 255 -> {
                out.write(0x4c)
                out.write(bytes.size)
                out.write(bytes)
            }
            bytes.size <= 65_535 -> {
                out.write(0x4d)
                out.write(bytes.size and 0xff)
                out.write((bytes.size ushr 8) and 0xff)
                out.write(bytes)
            }
            else -> {
                out.write(0x4e)
                writeInt32(out, bytes.size)
                out.write(bytes)
            }
        }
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

    private fun requireNonEmpty(inputs: List<UnsignedInput>, outputs: List<TxOutput>) {
        require(inputs.isNotEmpty()) { "transaction needs at least one input" }
        require(outputs.isNotEmpty()) { "transaction needs at least one output" }
    }

    private fun writeInt32(out: ByteArrayOutputStream, value: Int) {
        out.write(ByteBuffer.allocate(4).order(ByteOrder.LITTLE_ENDIAN).putInt(value).array())
    }

    private fun writeInt64(out: ByteArrayOutputStream, value: Long) {
        out.write(ByteBuffer.allocate(8).order(ByteOrder.LITTLE_ENDIAN).putLong(value).array())
    }
}
