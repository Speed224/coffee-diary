package dev.speed224.coffeediary

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.provider.MediaStore
import android.provider.OpenableColumns
import androidx.annotation.RequiresApi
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
// 4723 was the F1 single-document Drive choice (replaced by ADR-0037).
private const val REQUEST_CHOOSE_TREE = 4724

private const val DEFAULT_FOLDER = "Coffee Diary"

/** Mirrors `maxDataJsonBytes` (32 MiB) of the Dart import reader, plus room for photos. */
private const val MAX_OPEN_BYTES = (32L + 512L) shl 20

/** Platform side of `coffee_diary/files` (ADR-0019): share, save, open and backup location. */
class FilesChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "coffee_diary/files")
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** The one picker that is open; [file] is what "save as" will copy. */
    private class Pending(
        val code: Int,
        val result: MethodChannel.Result,
        val file: File?,
        val fileName: String? = null,
        val folderName: String? = null,
    )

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
                "saveImageToGallery" -> saveImageToGallery(call, result)
                "openFile" -> openFile(result)
                "chooseBackupLocation" -> chooseBackupLocation(call, result)
                "writeBackup" -> writeBackup(call, result)
                "readBackup" -> readBackup(call, result)
                "releaseBackupLocation" -> {
                    release(call.argument<String>("ref"))
                    result.success(null)
                }
                // Android needs no background task: the process lives on while the write runs.
                "beginBackgroundWork" -> result.success(null)
                "endBackgroundWork" -> result.success(null)
                "openUrl" -> openUrl(call, result)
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
        call.argument<String>("text")?.let { send.putExtra(Intent.EXTRA_TEXT, it) }
        activity.startActivity(Intent.createChooser(send, null))
        result.success(null)
    }

    /**
     * Hands an https link to the browser; the app itself loads nothing (no INTERNET use). No
     * `<queries>` entry is needed: startActivity is not a package query, and a missing browser
     * surfaces as ActivityNotFoundException, answered with false.
     */
    private fun openUrl(call: MethodCall, result: MethodChannel.Result) {
        val uri = Uri.parse(call.argument<String>("url") ?: return bad(result))
        if (uri.scheme != "https") return result.error("bad_args", "https links only", null)
        val view = Intent(Intent.ACTION_VIEW, uri)
            .addCategory(Intent.CATEGORY_BROWSABLE)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            activity.startActivity(view)
            result.success(true)
        } catch (e: ActivityNotFoundException) {
            result.success(false)
        }
    }

    private fun saveAs(call: MethodCall, result: MethodChannel.Result) {
        val file = File(call.argument<String>("path") ?: return bad(result))
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(call.argument<String>("mimeType") ?: "application/octet-stream")
            .putExtra(Intent.EXTRA_TITLE, call.argument<String>("fileName") ?: file.name)
        launch(REQUEST_SAVE, intent, result, file)
    }

    /**
     * Adds a PNG to Pictures/<album> through MediaStore: no permission on API 29+. Older
     * versions would need WRITE_EXTERNAL_STORAGE, so they answer "unsupported" and Dart offers
     * the "save as" picker instead.
     */
    private fun saveImageToGallery(call: MethodCall, result: MethodChannel.Result) {
        val bytes = call.argument<ByteArray>("bytes") ?: return bad(result)
        val fileName = call.argument<String>("fileName") ?: return bad(result)
        val album = call.argument<String>("album") ?: DEFAULT_FOLDER
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return result.success("unsupported")
        background(result) {
            insertPng(bytes, fileName, album)
            "saved"
        }
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun insertPng(bytes: ByteArray, fileName: String, album: String) {
        val resolver = activity.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(
                MediaStore.Images.Media.RELATIVE_PATH,
                "${Environment.DIRECTORY_PICTURES}/$album",
            )
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val collection = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = resolver.insert(collection, values)
            ?: throw IOException("MediaStore refused the image")
        try {
            val out = resolver.openOutputStream(uri) ?: throw FileNotFoundException(uri.toString())
            out.use { it.write(bytes) }
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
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

    private val persistFlags = Intent.FLAG_GRANT_READ_URI_PERMISSION or
        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION

    /**
     * A tree grant in which the "Coffee Diary" folder and the file are created on the result (ADR-0036).
     * Google Drive goes through the Drive API instead (ADR-0037).
     */
    private fun chooseBackupLocation(call: MethodCall, result: MethodChannel.Result) {
        val fileName = call.argument<String>("fileName") ?: "coffee-diary-backup.zip"
        val folderName = call.argument<String>("folderName") ?: DEFAULT_FOLDER
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(persistFlags)
        launch(REQUEST_CHOOSE_TREE, intent, result, null, fileName, folderName)
    }

    private fun launch(
        code: Int,
        intent: Intent,
        result: MethodChannel.Result,
        file: File?,
        fileName: String? = null,
        folderName: String? = null,
    ) {
        if (pending != null) return result.error("busy", "A picker is already open", null)
        pending = Pending(code, result, file, fileName, folderName)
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
            REQUEST_CHOOSE_TREE -> chosenTree(uri, data, request.fileName!!, request.folderName!!, request.result)
        }
        return true
    }

    /** Backups need to read the location's presence and write it: both grants or none. */
    private fun takeGrant(uri: Uri, data: Intent) {
        val both = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        if (data.flags and both != both) throw SecurityException("read and write access are required")
        activity.contentResolver.takePersistableUriPermission(uri, both)
    }

    private fun providerLabel(uri: Uri): String? = activity.packageManager
        .resolveContentProvider(uri.authority ?: "", 0)
        ?.loadLabel(activity.packageManager)?.toString()

    /** Tree result: grant, then make sure the folder and file exist; the stored ref is the tree URI. */
    private fun chosenTree(
        tree: Uri,
        data: Intent,
        fileName: String,
        folderName: String,
        result: MethodChannel.Result,
    ) {
        // A grant that existed before this pick may be the current backup location (same folder re-picked).
        val alreadyGranted = activity.contentResolver.persistedUriPermissions.any { it.uri == tree }
        try {
            takeGrant(tree, data)
        } catch (e: SecurityException) {
            return result.error("notPersistable", e.message, null)
        }
        background(result) {
            // A backup already there is left untouched and reported (ADR-0053): never overwritten before a choice.
            val pick = try {
                inspectTarget(tree, fileName, folderName)
            } catch (e: Exception) {
                null
            }
            if (pick == null) {
                if (!alreadyGranted) release(tree.toString())
                throw TreeRejected()
            }
            val treeRoot = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
            val picked = displayName(treeRoot) ?: ""
            val provider = providerLabel(tree)
            val label = listOfNotNull(provider?.takeIf { it.isNotEmpty() }, picked.takeIf { it.isNotEmpty() })
                .joinToString(" \u00b7 ")
            mapOf(
                "ref" to tree.toString(),
                "label" to (if (picked == folderName) label else "$label \u203a $folderName"),
                "existing" to pick.found,
            )
        }
    }

    /** The outcome of a pick: [found] is the backup already there (null = none, the file is ready). */
    private class Pick(val found: Map<String, Any?>?)

    /** A backup whose size and date are unknown: still a backup (fail closed). */
    private val unknownBackup: Map<String, Any?> = mapOf("size" to null, "modified" to null)

    /**
     * Finds or creates the folder, then reports a backup file already there or creates an empty one.
     * Fails closed: a listing still loading, or a create the provider renamed ("… (1).zip": a same-named
     * file or folder exists that the listing did not show) counts as a backup with unknown metadata. Null when the
     * provider refuses the folder or the file.
     */
    private fun inspectTarget(tree: Uri, fileName: String, folderName: String): Pick? {
        val rootId = DocumentsContract.getTreeDocumentId(tree)
        val dir = findDir(tree, folderName) ?: run {
            // A folder the listing does not show yet may hold a backup.
            if (childrenLoading(tree, rootId)) return Pick(unknownBackup)
            val created = resolveDir(tree, folderName) ?: return null
            if (displayName(created) != folderName) return renamed(created)
            created
        }
        val dirId = DocumentsContract.getDocumentId(dir)
        findChild(tree, dirId, fileName, directory = false)?.let { return Pick(foundBackup(tree, it)) }
        if (childrenLoading(tree, dirId)) return Pick(unknownBackup)
        val created = DocumentsContract.createDocument(activity.contentResolver, dir, "application/zip", fileName)
            ?: return null
        return if (displayName(created) == fileName) Pick(null) else renamed(created)
    }

    /** The provider gave [created] another name because the wanted one is taken: drop it, assume a backup. */
    private fun renamed(created: Uri): Pick {
        try {
            DocumentsContract.deleteDocument(activity.contentResolver, created)
        } catch (e: Exception) {
            // Best effort: an empty stray file or folder.
        }
        return Pick(unknownBackup)
    }

    /** Whether the provider is still loading the children of [parentId] (a cloud listing). */
    private fun childrenLoading(tree: Uri, parentId: String): Boolean {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId)
        return try {
            activity.contentResolver.query(children, arrayOf(Document.COLUMN_DOCUMENT_ID), null, null, null)
                ?.use { it.extras?.getBoolean(DocumentsContract.EXTRA_LOADING) == true } ?: false
        } catch (e: Exception) {
            false
        }
    }

    /**
     * Size and last-modified time (ms) of a backup file already in the folder. Fails closed: anything the
     * provider does not say is null, and the file still counts. Only on local storage is a 0-byte file
     * "no backup" (an earlier pick created it and nothing was written); a cloud provider may report 0
     * for a file it has not fetched.
     */
    private fun foundBackup(tree: Uri, file: Uri): Map<String, Any?>? {
        val local = tree.authority == "com.android.externalstorage.documents"
        val projection = arrayOf(Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED)
        try {
            activity.contentResolver.query(file, projection, null, null, null)?.use { c ->
                if (c.extras?.getBoolean(DocumentsContract.EXTRA_LOADING) == true) return unknownBackup
                if (!c.moveToFirst()) return unknownBackup
                val size = if (c.isNull(0)) null else c.getLong(0)
                if (size == 0L && local) return null
                val modified = if (c.isNull(1)) null else c.getLong(1).takeIf { it > 0 }
                return mapOf("size" to size?.takeIf { it > 0 }, "modified" to modified)
            }
        } catch (e: Exception) {
            return unknownBackup
        }
        return unknownBackup
    }

    /**
     * Copies the backup file of the location [ref] to the app-cache path [path] (the guard's Restore,
     * ADR-0053). Read only: nothing is created in the folder; a missing file is an error.
     */
    private fun readBackup(call: MethodCall, result: MethodChannel.Result) {
        val uri = Uri.parse(call.argument<String>("ref") ?: return bad(result))
        val target = File(call.argument<String>("path") ?: return bad(result))
        val fileName = call.argument<String>("fileName") ?: return bad(result)
        val folderName = call.argument<String>("folderName") ?: DEFAULT_FOLDER
        val cache = activity.cacheDir.canonicalFile
        // Only into the app's own cache.
        if (!target.canonicalPath.startsWith(cache.path + File.separator)) {
            return result.error("bad_args", "path must be under the cache directory", null)
        }
        background(result) {
            val source = if (DocumentsContract.isTreeUri(uri)) {
                val dir = findDir(uri, folderName) ?: throw FileNotFoundException(folderName)
                findChild(uri, DocumentsContract.getDocumentId(dir), fileName, directory = false)
                    ?: throw FileNotFoundException(fileName)
            } else {
                uri
            }
            val part = File(target.path + ".part")
            try {
                activity.contentResolver.openInputStream(source)!!.use { input ->
                    part.outputStream().use { copyLimited(input, it) }
                }
                if (!part.renameTo(target)) throw IOException("rename failed")
            } finally {
                part.delete()
            }
            null
        }
    }

    private class TreeRejected : Exception("This location can't hold the backup folder")

    /**
     * The backup file inside the "Coffee Diary" folder of [tree]: the picked folder when it already has
     * that name, else a child directory of that name (found or created); the file is found or created.
     * Null when the provider refuses to create it.
     */
    private fun resolveTarget(tree: Uri, fileName: String, folderName: String): Uri? {
        val dir = resolveDir(tree, folderName) ?: return null
        return findChild(tree, DocumentsContract.getDocumentId(dir), fileName, directory = false)
            ?: DocumentsContract.createDocument(activity.contentResolver, dir, "application/zip", fileName)
    }

    /** The "Coffee Diary" folder of [tree] (see [resolveTarget]), created when missing; null when refused. */
    private fun resolveDir(tree: Uri, folderName: String): Uri? {
        val rootId = DocumentsContract.getTreeDocumentId(tree)
        val root = DocumentsContract.buildDocumentUriUsingTree(tree, rootId)
        return findDir(tree, folderName)
            ?: DocumentsContract.createDocument(activity.contentResolver, root, Document.MIME_TYPE_DIR, folderName)
    }

    /** The "Coffee Diary" folder of [tree] when it exists: the picked folder itself or its child. */
    private fun findDir(tree: Uri, folderName: String): Uri? {
        val rootId = DocumentsContract.getTreeDocumentId(tree)
        val root = DocumentsContract.buildDocumentUriUsingTree(tree, rootId)
        if (displayName(root) == folderName) return root
        return findChild(tree, rootId, folderName, directory = true)
    }

    /** A child of [parentId] under [tree] with exactly [name]; null when none. */
    private fun findChild(tree: Uri, parentId: String, name: String, directory: Boolean): Uri? {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId)
        val projection = arrayOf(
            Document.COLUMN_DOCUMENT_ID,
            Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE,
        )
        activity.contentResolver.query(children, projection, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val isDir = c.getString(2) == Document.MIME_TYPE_DIR
                if (c.getString(1) == name && isDir == directory) {
                    return DocumentsContract.buildDocumentUriUsingTree(tree, c.getString(0))
                }
            }
        }
        return null
    }

    private fun writeBackup(call: MethodCall, result: MethodChannel.Result) {
        val file = File(call.argument<String>("path") ?: return bad(result))
        val uri = Uri.parse(call.argument<String>("ref") ?: return bad(result))
        if (DocumentsContract.isTreeUri(uri)) {
            val fileName = call.argument<String>("fileName") ?: file.name
            val folderName = call.argument<String>("folderName") ?: DEFAULT_FOLDER
            return background(result) {
                val granted = activity.contentResolver.persistedUriPermissions
                    .any { it.uri == uri && it.isReadPermission && it.isWritePermission }
                if (!granted) return@background status("unavailable")
                try {
                    // A deleted folder or file is re-created, so backups never pause for it.
                    val target = resolveTarget(uri, fileName, folderName)
                        ?: return@background status("unavailable")
                    writeTo(file, target)
                    status("ok")
                } catch (e: FileNotFoundException) {
                    status("unavailable")
                } catch (e: SecurityException) {
                    status("unavailable")
                } catch (e: IllegalArgumentException) {
                    status("unavailable")
                } catch (e: IOException) {
                    status("failed")
                }
            }
        }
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
        // The source first: opening the target empties the backup it holds.
        file.inputStream().use { input ->
            val out = activity.contentResolver.openOutputStream(uri, mode)
                ?: throw FileNotFoundException(uri.toString())
            out.use { input.copyTo(it) }
        }
    }

    /** Runs [work] off the main thread and replies on it. */
    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        executor.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: TreeRejected) {
                main.post { result.error("notPersistable", e.message, null) }
            } catch (e: Exception) {
                main.post { result.error("io", e.message, null) }
            }
        }
    }

    private fun bad(result: MethodChannel.Result) =
        result.error("bad_args", "missing argument", null)
}
