package app.dogewallet.core

import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test
import java.nio.ByteBuffer

class YuvQrTest {
    @Test
    fun packsPaddedCamera2PlaneShorterThanRowStrideTimesHeight() {
        val width = 4
        val height = 3
        val rowStride = 8
        val pixelStride = 1
        val bufferSize = rowStride * (height - 1) + width
        val raw = ByteArray(bufferSize) { 0x7f }
        var value = 1
        for (y in 0 until height) {
            for (x in 0 until width) {
                raw[y * rowStride + x] = value.toByte()
                value++
            }
        }
        val packed = YuvLuminance.packYPlane(ByteBuffer.wrap(raw), width, height, rowStride, pixelStride)
        assertArrayEquals(byteArrayOf(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12), packed)
    }

    @Test
    fun packsPixelStrideGreaterThanOne() {
        val width = 3
        val height = 2
        val pixelStride = 2
        val rowStride = 8
        val raw = ByteArray(rowStride * height) { 0 }
        raw[0] = 11
        raw[2] = 12
        raw[4] = 13
        raw[8] = 21
        raw[10] = 22
        raw[12] = 23
        val packed = YuvLuminance.packYPlane(ByteBuffer.wrap(raw), width, height, rowStride, pixelStride)
        assertArrayEquals(byteArrayOf(11, 12, 13, 21, 22, 23), packed)
    }

    @Test
    fun rotatesLuminanceClockwise() {
        val image = LumaImage(byteArrayOf(1, 2, 3, 4, 5, 6), width = 3, height = 2)
        val rotated = YuvLuminance.rotate(image, 90)
        assertEquals(2, rotated.width)
        assertEquals(3, rotated.height)
        assertArrayEquals(byteArrayOf(4, 1, 5, 2, 6, 3), rotated.bytes)
    }

    @Test
    fun decodesQrFromPaddedYuvAndInvertedMonitorImage() {
        val payload = "dogecoin:DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC?amount=1.25&label=Core"
        val rendered = renderQr(payload, inverted = false)
        val packed = packWithCamera2Padding(rendered)
        assertEquals(payload, QrDecoder.decode(packed.bytes, packed.width, packed.height))

        val inverted = renderQr(payload, inverted = true)
        assertEquals(payload, QrDecoder.decode(inverted.bytes, inverted.width, inverted.height))
        assertNull(QrDecoder.decode(ByteArray(16 * 16) { 0x7f }, 16, 16))
    }

    private fun packWithCamera2Padding(image: LumaImage): LumaImage {
        val rowStride = image.width + 16
        val bufferSize = rowStride * (image.height - 1) + image.width
        val raw = ByteArray(bufferSize) { 0x55 }
        for (y in 0 until image.height) {
            System.arraycopy(image.bytes, y * image.width, raw, y * rowStride, image.width)
        }
        val packed = YuvLuminance.packYPlane(ByteBuffer.wrap(raw), image.width, image.height, rowStride, 1)
        return LumaImage(packed, image.width, image.height)
    }

    private fun renderQr(content: String, inverted: Boolean): LumaImage {
        val matrix = QRCodeWriter().encode(content, BarcodeFormat.QR_CODE, 96, 96)
        val quiet = 8
        val width = matrix.width + quiet * 2
        val height = matrix.height + quiet * 2
        val bytes = ByteArray(width * height) { if (inverted) 0x00 else 0xff.toByte() }
        for (y in 0 until matrix.height) {
            for (x in 0 until matrix.width) {
                val dark = matrix[x, y]
                val value = when {
                    inverted && dark -> 0xff.toByte()
                    inverted && !dark -> 0x00
                    dark -> 0x00
                    else -> 0xff.toByte()
                }
                bytes[(y + quiet) * width + (x + quiet)] = value
            }
        }
        return LumaImage(bytes, width, height)
    }
}
