package io.github.speed224.coffeediary

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.util.concurrent.Executors

private const val REQUEST_SAVE = 4721
private const val REQUEST_OPEN = 4722
private const val REQUEST_CHOOSE = 4723

/** Mirrors `maxDataJsonBytes` (32 MiB) of the Dart import reader, plus room for photos. */
private const val MAX_OPEN_BYTES = (32L + 512L) shl 20

/** Platform side of `coffee_diary/files` (ADR-0019): share, save, open and backup location. */
class FilesChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "coffee_diary/files")
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** The one picker that is open; [file] is what "save as" will copy. */
    private class Pending(val code: Int, val result: MethodChannel.Result, val file: File?)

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
                "share" -> share(call, result)
                "saveAs" -> saveAs(call, result)
                "openFile" -> openFile(result)
                "chooseBackupLocation" -> chooseBackupLocation(call, result)
                "writeBackup" -> writeBackup(call, result)
                "releaseBackupLocation" -> {
                    release(call.argument<String>("ref"))
                    result.success(null)
                }
                // Android needs no background task: the process lives on while the write runs.
                "beginBackgroundWork" -> result.success(null)
                "endBackgroundWork" -> result.success(null)
                else -> result.notImplemented()
            }
        } catch (e: ActivityNotFoundException) {
            result.error("noHandler", e.message, null)
        } catch (e: Exception) {
            result.error("io", e.message, null)
        }
    }

    private fun share(call: MethodCall, result: MethodChannel.Result) {
        val file = File(call.argument<String>("path") ?: return bad(result))
        val exports = File(activity.cacheDir, "exports").canonicalFile
        // Only what the export code prepared may leave the app.
        if (!file.canonicalPath.startsWith(exports.path + File.separator)) {
            return result.error("bad_args", "file must be under cache/exports/", null)
        }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.files", file)
        val send = Intent(Intent.ACTION_SEND)
            .setType(call.argument<String>("mimeType") ?: "application/octet-stream")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        activity.startActivity(Intent.createChooser(send, null))
        result.success(null)
    }

    private fun saveAs(call: MethodCall, result: MethodChannel.Result) {
        val file = File(call.argument<String>("path") ?: return bad(result))
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(call.argument<String>("mimeType") ?: "application/octet-stream")
            .putExtra(Intent.EXTRA_TITLE, call.argument<String>("fileName") ?: file.name)
        launch(REQUEST_SAVE, intent, result, file)
    }

    private fun openFile(result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
            .putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf(
                    "application/zip",
                    "application/x-zip-compressed",
                    "application/json",
                    "application/octet-stream",
                ),
            )
        launch(REQUEST_OPEN, intent, result, null)
    }

    /** On Android the backup location is the backup FILE itself (Drive has no folder picker). */
    private fun chooseBackupLocation(call: MethodCall, result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/zip")
            .putExtra(Intent.EXTRA_TITLE, call.argument<String>("fileName") ?: "coffee-diary-backup.zip")
            .addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
        launch(REQUEST_CHOOSE, intent, result, null)
    }

    private fun launch(code: Int, intent: Intent, result: MethodChannel.Result, file: File?) {
        if (pending != null) return result.error("busy", "A picker is already open", null)
        pending = Pending(code, result, file)
        try {
            activity.startActivityForResult(intent, code)
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error("noHandler", e.message, null)
        }
    }

    /** Called by [MainActivity]'s single dispatcher; true when the request was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        val request = pending?.takeIf { it.code == requestCode } ?: return false
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            if (request.code == REQUEST_SAVE) request.result.success(false) else request.result.success(null)
            return true
        }
        when (request.code) {
            REQUEST_SAVE -> background(request.result) {
                writeTo(request.file!!, uri)
                true
            }
            REQUEST_OPEN -> background(request.result) {
                val dir = File(activity.cacheDir, "imports").apply { mkdirs() }
                val target = File(dir, "import.bin")
                target.delete()
                try {
                    activity.contentResolver.openInputStream(uri)!!.use { input ->
                        target.outputStream().use { copyLimited(input, it) }
                    }
                } catch (e: IOException) {
                    target.delete()
                    throw e
                }
                target.path
            }
            REQUEST_CHOOSE -> chosen(uri, data, request.result)
        }
        return true
    }

    private fun chosen(uri: Uri, data: Intent, result: MethodChannel.Result) {
        try {
            val both = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            // Backups need to read the file's presence and write it: both grants or none.
            if (data.flags and both != both) throw SecurityException("read and write access are required")
            activity.contentResolver.takePersistableUriPermission(uri, both)
        } catch (e: SecurityException) {
            return result.error("notPersistable", e.message, null)
        }
        val provider = activity.packageManager
            .resolveContentProvider(uri.authority ?: "", 0)
            ?.loadLabel(activity.packageManager)?.toString()
        val name = displayName(uri) ?: uri.lastPathSegment ?: ""
        result.success(
            mapOf(
                "ref" to uri.toString(),
                "label" to if (provider.isNullOrEmpty()) name else "$provider · $name",
            ),
        )
    }

    private fun writeBackup(call: MethodCall, result: MethodChannel.Result) {
        val file = File(call.argument<String>("path") ?: return bad(result))
        val uri = Uri.parse(call.argument<String>("ref") ?: return bad(result))
        background(result) {
            val granted = activity.contentResolver.persistedUriPermissions
                .any { it.uri == uri && it.isReadPermission && it.isWritePermission }
            if (!granted || !exists(uri)) return@background status("unavailable")
            try {
                writeTo(file, uri)
                status("ok")
            } catch (e: FileNotFoundException) {
                status("unavailable")
            } catch (e: SecurityException) {
                status("unavailable")
            } catch (e: IOException) {
                status("failed")
            }
        }
    }

    private fun status(value: String) = mapOf("status" to value)

    /** A deleted or moved document no longer answers a metadata query. */
    private fun exists(uri: Uri): Boolean = try {
        activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { it.moveToFirst() } ?: false
    } catch (e: SecurityException) {
        false
    } catch (e: IllegalArgumentException) {
        false
    }

    private fun displayName(uri: Uri): String? = try {
        activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
    } catch (e: Exception) {
        null
    }

    private fun release(ref: String?) {
        if (ref == null) return
        val uri = Uri.parse(ref)
        try {
            activity.contentResolver.releasePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (e: Exception) {
            // Already gone: nothing to release.
        }
    }

    /** Replaces the document with [file]; some providers refuse mode "wt", so retry with "rwt". */
    private fun writeTo(file: File, uri: Uri) {
        try {
            copyTo(file, uri, "wt")
        } catch (e: IllegalArgumentException) {
            copyTo(file, uri, "rwt")
        } catch (e: UnsupportedOperationException) {
            copyTo(file, uri, "rwt")
        }
    }

    /** Copies at most [MAX_OPEN_BYTES]; a bigger file is refused (never a backup of ours). */
    private fun copyLimited(input: java.io.InputStream, output: java.io.OutputStream) {
        val buffer = ByteArray(64 * 1024)
        var total = 0L
        while (true) {
            val read = input.read(buffer)
            if (read < 0) return
            total += read
            if (total > MAX_OPEN_BYTES) throw IOException("file too large")
            output.write(buffer, 0, read)
        }
    }

    private fun copyTo(file: File, uri: Uri, mode: String) {
        val out = activity.contentResolver.openOutputStream(uri, mode)
            ?: throw FileNotFoundException(uri.toString())
        out.use { stream -> file.inputStream().use { it.copyTo(stream) } }
    }

    /** Runs [work] off the main thread and replies on it. */
    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        executor.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error("io", e.message, null) }
            }
        }
    }

    private fun bad(result: MethodChannel.Result) =
        result.error("bad_args", "missing argument", null)
}
