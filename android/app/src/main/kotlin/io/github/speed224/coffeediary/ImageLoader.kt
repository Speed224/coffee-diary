package io.github.speed224.coffeediary

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import kotlin.math.max

/** An image that cannot be decoded on this device (ADR-0022: reported as `unreadable`). */
class UnreadableImageException : Exception("unreadable image")

/** Decodes images upright and downscaled (ADR-0022, ADR-0023). Shared by capture and OCR. */
object ImageLoader {
    /** The image at [path], long edge at most [maxEdge], EXIF orientation applied to the pixels. */
    fun loadUpright(path: String, maxEdge: Int): Bitmap {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        val longEdge = max(bounds.outWidth, bounds.outHeight)
        if (longEdge <= 0) throw UnreadableImageException()

        // Largest power of two that keeps the long edge at or above maxEdge.
        var sample = 1
        while (longEdge / (sample * 2) >= maxEdge) sample *= 2
        val options = BitmapFactory.Options().apply { inSampleSize = sample }
        val decoded = BitmapFactory.decodeFile(path, options) ?: throw UnreadableImageException()

        val matrix = Matrix()
        val decodedEdge = max(decoded.width, decoded.height)
        if (decodedEdge > maxEdge) {
            val scale = maxEdge.toFloat() / decodedEdge
            matrix.postScale(scale, scale)
        }
        applyOrientation(matrix, orientationOf(path))
        if (matrix.isIdentity) return decoded
        // `filter` = true: bilinear resampling for the exact scale.
        val result = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
        if (result !== decoded) decoded.recycle()
        return result
    }

    private fun orientationOf(path: String): Int = try {
        ExifInterface(path).getAttributeInt(
            ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL,
        )
    } catch (e: Exception) {
        ExifInterface.ORIENTATION_NORMAL
    }

    private fun applyOrientation(matrix: Matrix, orientation: Int) {
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.postRotate(90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.postRotate(-90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
        }
    }
}
