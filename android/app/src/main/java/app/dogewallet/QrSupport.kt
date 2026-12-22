package app.dogewallet

import android.graphics.Bitmap
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import app.dogewallet.core.LumaImage
import app.dogewallet.core.QrDecoder
import app.dogewallet.core.YuvLuminance
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter

object QrSupport {
    fun bitmap(content: String, size: Int = 768): Bitmap {
        val matrix = QRCodeWriter().encode(content, BarcodeFormat.QR_CODE, size, size)
        val pixels = IntArray(size * size)
        for (y in 0 until size) {
            for (x in 0 until size) {
                pixels[y * size + x] = if (matrix[x, y]) 0xFF1A1612.toInt() else 0xFFFFFFFF.toInt()
            }
        }
        return Bitmap.createBitmap(pixels, size, size, Bitmap.Config.ARGB_8888)
    }
}

class QrAnalyzer(private val onCode: (String) -> Unit) : ImageAnalysis.Analyzer {
    @Volatile private var lastText: String? = null
    @Volatile private var lastAtMs = 0L

    override fun analyze(image: ImageProxy) {
        try {
            val plane = image.planes[0]
            val packed = YuvLuminance.packYPlane(
                buffer = plane.buffer,
                width = image.width,
                height = image.height,
                rowStride = plane.rowStride,
                pixelStride = plane.pixelStride,
            )
            val upright = YuvLuminance.rotate(
                LumaImage(packed, image.width, image.height),
                image.imageInfo.rotationDegrees,
            )
            val text = QrDecoder.decode(upright.bytes, upright.width, upright.height) ?: return
            val now = System.currentTimeMillis()
            if (text == lastText && now - lastAtMs < 1_500L) return
            lastText = text
            lastAtMs = now
            onCode(text)
        } catch (_: Exception) {
            // Keep scanning; a single bad frame should not stop the camera.
        } finally {
            image.close()
        }
    }
}
