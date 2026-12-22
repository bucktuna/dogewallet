package app.dogewallet.core

import java.nio.ByteBuffer

data class LumaImage(
    val bytes: ByteArray,
    val width: Int,
    val height: Int,
)

/**
 * Packs CameraX / Camera2 Y planes into a tight luminance buffer.
 *
 * Pixel and other Camera2 devices often report `rowStride > width`, and the Y
 * buffer is commonly `rowStride * (height - 1) + width` rather than
 * `rowStride * height`. ZXing's PlanarYUVLuminanceSource rejects that short
 * buffer when `dataWidth` is set to `rowStride`, so every frame fails to decode.
 */
object YuvLuminance {
    fun packYPlane(
        buffer: ByteBuffer,
        width: Int,
        height: Int,
        rowStride: Int,
        pixelStride: Int,
    ): ByteArray {
        require(width > 0 && height > 0) { "image size must be positive" }
        require(pixelStride > 0) { "pixelStride must be positive" }
        require(rowStride >= width) { "rowStride must cover the image width" }
        val src = buffer.duplicate()
        src.rewind()
        val out = ByteArray(width * height)
        if (pixelStride == 1 && rowStride == width && src.remaining() >= out.size) {
            src.get(out)
            return out
        }
        var outIndex = 0
        for (y in 0 until height) {
            val rowStart = y * rowStride
            for (x in 0 until width) {
                val index = rowStart + x * pixelStride
                out[outIndex++] = if (index < src.limit()) src.get(index) else 0
            }
        }
        return out
    }

    fun rotate(image: LumaImage, degrees: Int): LumaImage {
        return when (((degrees % 360) + 360) % 360) {
            90 -> rotate90(image)
            180 -> rotate180(image)
            270 -> rotate270(image)
            else -> image
        }
    }

    private fun rotate90(image: LumaImage): LumaImage {
        val out = ByteArray(image.bytes.size)
        val newWidth = image.height
        val newHeight = image.width
        for (y in 0 until image.height) {
            for (x in 0 until image.width) {
                val destX = image.height - 1 - y
                val destY = x
                out[destY * newWidth + destX] = image.bytes[y * image.width + x]
            }
        }
        return LumaImage(out, newWidth, newHeight)
    }

    private fun rotate180(image: LumaImage): LumaImage {
        val out = ByteArray(image.bytes.size)
        val last = image.bytes.lastIndex
        for (i in image.bytes.indices) {
            out[last - i] = image.bytes[i]
        }
        return LumaImage(out, image.width, image.height)
    }

    private fun rotate270(image: LumaImage): LumaImage {
        val out = ByteArray(image.bytes.size)
        val newWidth = image.height
        val newHeight = image.width
        for (y in 0 until image.height) {
            for (x in 0 until image.width) {
                val destX = y
                val destY = image.width - 1 - x
                out[destY * newWidth + destX] = image.bytes[y * image.width + x]
            }
        }
        return LumaImage(out, newWidth, newHeight)
    }
}
