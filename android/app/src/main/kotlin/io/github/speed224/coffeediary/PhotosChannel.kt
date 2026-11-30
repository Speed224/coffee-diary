package io.github.speed224.coffeediary

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ext.SdkExtensions
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

private const val REQUEST_CAMERA = 4731
private const val REQUEST_GALLERY = 4732

/**
 * Platform side of `coffee_diary/photos` (ADR-0022): camera, gallery and normalization.
 *
 * No permission is involved: the camera app writes into our FileProvider, and the Photo Picker
 * (or the document picker) hands over the one image the user chose.
 */
class PhotosChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "coffee_diary/photos")
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** The one capture that is open; [file] is where the camera writes (null for the gallery). */
    private class Pending(val code: Int, val result: MethodChannel.Result, val dir: File, val file: File?)

    private var pending: Pending? = null

    init {
        channel.setMethodCallHandler(::onCall)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        executor.shutdown()
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "capture" -> capture(call, result)
                "normalize" -> normalize(call, result)
                "openAppSettings" -> {
                    activity.startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(Uri.fromParts("package", activity.packageName, null))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("failed", e.message, null)
        }
    }

    private fun capture(call: MethodCall, result: MethodChannel.Result) {
        val source = call.argument<String>("source")
        val dir = File(call.argument<String>("dir") ?: return bad(result))
        val captures = File(activity.cacheDir, "captures").canonicalFile
        // Only the folder the janitor sweeps (and file_paths.xml exposes) is accepted.
        if (dir.canonicalPath != captures.path) {
            return result.error("bad_args", "dir must be cache/captures/", null)
        }
        if (pending != null) return result.error("busy", "A capture is already open", null)
        captures.mkdirs()
        when (source) {
            "camera" -> camera(captures, result)
            "gallery" -> gallery(captures, result)
            else -> bad(result)
        }
    }

    private fun camera(dir: File, result: MethodChannel.Result) {
        val file = File(dir, "${UUID.randomUUID()}.jpg")
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.files", file)
        val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE)
            .putExtra(MediaStore.EXTRA_OUTPUT, uri)
            .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        intent.clipData = ClipData.newRawUri("", uri)
        launch(REQUEST_CAMERA, intent, result, dir, file, "noCamera")
    }

    private fun gallery(dir: File, result: MethodChannel.Result) {
        val intent = if (photoPickerAvailable()) {
            Intent(MediaStore.ACTION_PICK_IMAGES)
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .setType("image/*")
        }
        launch(REQUEST_GALLERY, intent, result, dir, null, "failed")
    }

    private fun photoPickerAvailable(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ||
            (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2)

    private fun launch(
        code: Int,
        intent: Intent,
        result: MethodChannel.Result,
        dir: File,
        file: File?,
        missing: String,
    ) {
        pending = Pending(code, result, dir, file)
        try {
            activity.startActivityForResult(intent, code)
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error(missing, e.message, null)
        }
    }

    /** Called by [MainActivity]'s single dispatcher; true when the request was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        val request = pending?.takeIf { it.code == requestCode } ?: return false
        pending = null
        when (request.code) {
            REQUEST_CAMERA -> {
                val file = request.file!!
                if (resultCode == Activity.RESULT_OK && file.length() > 0) {
                    request.result.success(file.path)
                } else {
                    file.delete()
                    request.result.success(null)
                }
            }
            REQUEST_GALLERY -> {
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    request.result.success(null)
                } else {
                    background(request.result) { copyPick(uri, request.dir) }
                }
            }
        }
        return true
    }

    /** Copies the picked stream into the captures folder; the decoder sniffs the content. */
    private fun copyPick(uri: Uri, dir: File): String {
        val target = File(dir, "${UUID.randomUUID()}.img")
        try {
            val input = activity.contentResolver.openInputStream(uri) ?: throw IOException("no stream")
            input.use { source -> FileOutputStream(target).use { source.copyTo(it) } }
        } catch (e: Exception) {
            target.delete()
            throw e
        }
        return target.path
    }

    private fun normalize(call: MethodCall, result: MethodChannel.Result) {
        val src = call.argument<String>("src") ?: return bad(result)
        val dest = File(call.argument<String>("dest") ?: return bad(result))
        val maxEdge = call.argument<Int>("maxEdge") ?: 1600
        val quality = call.argument<Int>("quality") ?: 85
        background(result) {
            // Never overwrite an existing file.
            if (dest.exists()) throw IOException("destination exists")
            dest.parentFile?.mkdirs()
            val bitmap = ImageLoader.loadUpright(src, maxEdge)
            val tmp = File(dest.path + ".tmp")
            try {
                // Bitmap.compress writes the pixels only: no EXIF, GPS, camera model or date.
                FileOutputStream(tmp).use { bitmap.compress(Bitmap.CompressFormat.JPEG, quality, it) }
                if (dest.exists() || !tmp.renameTo(dest)) throw IOException("rename failed")
            } finally {
                tmp.delete()
                bitmap.recycle()
            }
            null
        }
    }

    /** Runs [work] off the main thread and replies on it. */
    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        executor.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: UnreadableImageException) {
                main.post { result.error("unreadable", e.message, null) }
            } catch (e: Throwable) {
                main.post { result.error("failed", e.message, null) }
            }
        }
    }

    private fun bad(result: MethodChannel.Result) =
        result.error("bad_args", "missing argument", null)
}
