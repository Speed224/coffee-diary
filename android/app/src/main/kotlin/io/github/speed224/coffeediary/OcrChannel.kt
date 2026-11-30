package io.github.speed224.coffeediary

import android.os.Handler
import android.os.Looper
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Platform side of `coffee_diary/ocr` (ADR-0023): bundled ML Kit Latin model, fully offline. */
class OcrChannel(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "coffee_diary/ocr")
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var client: TextRecognizer? = null

    init {
        channel.setMethodCallHandler(::onCall)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        release()
        executor.shutdown()
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "recognize" -> {
                val path = call.argument<String>("path")
                    ?: return result.error("bad_args", "missing path", null)
                recognize(path, call.argument<Int>("maxEdge") ?: 2560, result)
            }
            "release" -> {
                release()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun release() {
        client?.close()
        client = null
    }

    private fun recognize(path: String, maxEdge: Int, result: MethodChannel.Result) {
        executor.execute {
            try {
                // Decoding and rotating is the heavy part: off the main thread.
                val bitmap = ImageLoader.loadUpright(path, maxEdge)
                val width = bitmap.width.toDouble()
                val height = bitmap.height.toDouble()
                main.post {
                    try {
                        val recognizer = client
                            ?: TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                                .also { client = it }
                        recognizer.process(InputImage.fromBitmap(bitmap, 0))
                            .addOnSuccessListener { text ->
                                val lines = text.textBlocks.flatMap { it.lines }.mapNotNull { line ->
                                    val box = line.boundingBox ?: return@mapNotNull null
                                    mapOf(
                                        "text" to line.text,
                                        "left" to box.left / width,
                                        "top" to box.top / height,
                                        "width" to box.width() / width,
                                        "height" to box.height() / height,
                                        "confidence" to line.confidence.toDouble(),
                                    )
                                }
                                bitmap.recycle()
                                result.success(mapOf("lines" to lines))
                            }
                            .addOnFailureListener { e ->
                                bitmap.recycle()
                                result.error("failed", e.message, null)
                            }
                    } catch (e: Exception) {
                        bitmap.recycle()
                        result.error("failed", e.message, null)
                    }
                }
            } catch (e: UnreadableImageException) {
                main.post { result.error("unreadable", e.message, null) }
            } catch (e: Throwable) {
                // Includes OutOfMemoryError on a huge image: reported, never fatal.
                main.post { result.error("failed", e.message, null) }
            }
        }
    }
}
