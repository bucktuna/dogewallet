package app.dogewallet.core

data class ParsedTxInput(
    val txid: String,
    val vout: Long,
    val scriptSig: ByteArray,
    val sequence: Long,
)

data class ParsedTransaction(
    val version: Int,
    val inputs: List<ParsedTxInput>,
    val outputs: List<TxOutput>,
    val lockTime: Long,
    val txid: String,
)

object TransactionParser {
    const val MAX_SCRIPT_SIZE = 10_000

    fun txid(rawHex: String): String = Hex.encode(Hashes.hash256(decodeRaw(rawHex)).reversedArray())

    fun parse(rawHex: String): ParsedTransaction = parse(decodeRaw(rawHex))

    fun parse(raw: ByteArray): ParsedTransaction {
        val reader = ByteReader(raw)
        val version = reader.readUInt32().toInt()
        if (reader.remaining > 0 && reader.peek() == 0x00) {
            error("previous transaction is malformed")
        }
        val inputCount = reader.readVarInt()
        require(inputCount in 1..100_000) { "previous transaction is malformed" }
        val inputs = ArrayList<ParsedTxInput>(inputCount.toInt())
        repeat(inputCount.toInt()) {
            val prev = reader.read(32)
            val vout = reader.readUInt32()
            val scriptLen = reader.readVarInt()
            require(scriptLen <= MAX_SCRIPT_SIZE) { "previous transaction is malformed" }
            val scriptSig = reader.read(scriptLen.toInt())
            val sequence = reader.readUInt32()
            inputs.add(
                ParsedTxInput(
                    txid = Hex.encode(prev.reversedArray()),
                    vout = vout,
                    scriptSig = scriptSig,
                    sequence = sequence,
                )
            )
        }
        val outputCount = reader.readVarInt()
        require(outputCount in 1..100_000) { "previous transaction is malformed" }
        val outputs = ArrayList<TxOutput>(outputCount.toInt())
        repeat(outputCount.toInt()) {
            val value = reader.readInt64()
            require(value >= 0 && value <= Amount.MAX_MONEY_KOINU) { "previous transaction is malformed" }
            val scriptLen = reader.readVarInt()
            require(scriptLen <= MAX_SCRIPT_SIZE) { "previous transaction is malformed" }
            outputs.add(TxOutput(value, reader.read(scriptLen.toInt())))
        }
        val lockTime = reader.readUInt32()
        require(reader.remaining == 0) { "previous transaction is malformed" }
        return ParsedTransaction(
            version = version,
            inputs = inputs,
            outputs = outputs,
            lockTime = lockTime,
            txid = Hex.encode(Hashes.hash256(raw).reversedArray()),
        )
    }

    private fun decodeRaw(rawHex: String): ByteArray {
        val trimmed = rawHex.trim().removePrefix("\"").removeSuffix("\"")
        require(trimmed.isNotEmpty()) { "previous transaction is malformed" }
        return try {
            Hex.decode(trimmed)
        } catch (_: Exception) {
            error("previous transaction is malformed")
        }
    }
}

private class ByteReader(private val bytes: ByteArray) {
    private var offset = 0
    val remaining: Int get() = bytes.size - offset

    fun peek(): Int = bytes[offset].toInt() and 0xff

    fun read(count: Int): ByteArray {
        require(count >= 0 && offset + count <= bytes.size) { "previous transaction is truncated" }
        val slice = bytes.copyOfRange(offset, offset + count)
        offset += count
        return slice
    }

    fun readUInt8(): Int = read(1)[0].toInt() and 0xff

    fun readUInt32(): Long {
        val b = read(4)
        return (b[0].toLong() and 0xff) or
            ((b[1].toLong() and 0xff) shl 8) or
            ((b[2].toLong() and 0xff) shl 16) or
            ((b[3].toLong() and 0xff) shl 24)
    }

    fun readInt64(): Long {
        val b = read(8)
        var value = 0L
        for (i in 0 until 8) {
            value = value or ((b[i].toLong() and 0xff) shl (8 * i))
        }
        require(value >= 0) { "previous transaction is malformed" }
        return value
    }

    fun readVarInt(): Long {
        return when (val first = readUInt8()) {
            0xfd -> {
                val b = read(2)
                (b[0].toLong() and 0xff) or ((b[1].toLong() and 0xff) shl 8)
            }
            0xfe -> readUInt32()
            0xff -> {
                val b = read(8)
                var value = 0L
                for (i in 0 until 8) {
                    value = value or ((b[i].toLong() and 0xff) shl (8 * i))
                }
                require(value >= 0) { "previous transaction is malformed" }
                value
            }
            else -> first.toLong()
        }
    }
}
