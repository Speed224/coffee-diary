package dev.speed224.coffeediary

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.provider.DocumentsProvider
import java.io.File
import java.io.FileNotFoundException

/**
 * A documents provider over a real folder ([root], document id "root"), with the faults real
 * providers have: a listing still loading, a refused or renamed create, a refused write mode.
 */
class FakeStorage : DocumentsProvider() {
    lateinit var root: File
    var loading = false
    var refuseCreate = false
    var hidden: String? = null
    var refusedMode: String? = null
    var failOpen = false

    /** Files open, but reading and writing them fails. */
    var broken = false
    var unknownSize = false
    val openedModes = mutableListOf<String>()

    override fun onCreate() = true

    private fun fileOf(id: String) = if (id == "root") root else File(root, id)

    private fun idOf(file: File) = if (file == root) "root" else file.relativeTo(root).path

    private fun cursor(files: List<File>, projection: Array<out String>?): Cursor {
        val columns = projection ?: arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME)
        val cursor = MatrixCursor(columns)
        for (file in files) {
            cursor.addRow(
                columns.map {
                    when (it) {
                        Document.COLUMN_DOCUMENT_ID -> idOf(file)
                        Document.COLUMN_DISPLAY_NAME -> file.name
                        Document.COLUMN_MIME_TYPE ->
                            if (file.isDirectory) Document.MIME_TYPE_DIR else "application/zip"
                        Document.COLUMN_SIZE -> if (unknownSize) null else file.length()
                        Document.COLUMN_LAST_MODIFIED -> if (unknownSize) null else file.lastModified()
                        else -> null
                    }
                },
            )
        }
        cursor.extras = Bundle().apply { putBoolean(DocumentsContract.EXTRA_LOADING, loading) }
        return cursor
    }

    override fun queryRoots(projection: Array<out String>?): Cursor = MatrixCursor(arrayOf())

    override fun queryDocument(documentId: String, projection: Array<out String>?): Cursor {
        val file = fileOf(documentId)
        if (!file.exists()) throw FileNotFoundException(documentId)
        return cursor(listOf(file), projection)
    }

    override fun queryChildDocuments(
        parentDocumentId: String,
        projection: Array<out String>?,
        sortOrder: String?,
    ): Cursor = cursor(
        fileOf(parentDocumentId).listFiles().orEmpty().filter { it.name != hidden }.sorted(),
        projection,
    )

    override fun isChildDocument(parentDocumentId: String, documentId: String) = true

    override fun createDocument(parentDocumentId: String, mimeType: String, displayName: String): String {
        if (refuseCreate) throw FileNotFoundException("read-only provider")
        // As the system's storage does when the name is taken.
        val taken = File(fileOf(parentDocumentId), displayName).exists()
        val name = when {
            !taken -> displayName
            mimeType == Document.MIME_TYPE_DIR -> "$displayName (1)"
            else -> displayName.replace(".zip", " (1).zip")
        }
        val file = File(fileOf(parentDocumentId), name)
        if (mimeType == Document.MIME_TYPE_DIR) file.mkdir() else file.createNewFile()
        return idOf(file)
    }

    override fun deleteDocument(documentId: String) {
        fileOf(documentId).delete()
    }

    override fun openDocument(
        documentId: String,
        mode: String,
        signal: CancellationSignal?,
    ): ParcelFileDescriptor {
        openedModes += mode
        if (mode == refusedMode) throw IllegalArgumentException("unsupported mode $mode")
        if (failOpen) throw FileNotFoundException(documentId)
        val file = ParcelFileDescriptor.open(fileOf(documentId), ParcelFileDescriptor.parseMode(mode))
        if (broken) file.close()
        return file
    }
}

/**
 * What the content resolver talks to: Robolectric queries with the pre-Android 8 call, which
 * [DocumentsProvider] refuses, so this passes everything on in the current form.
 */
class StorageGateway : ContentProvider() {
    lateinit var storage: FakeStorage

    override fun onCreate() = true

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor? = storage.query(uri, projection, null, null)

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle? = storage.call(method, arg, extras)

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor? = storage.openFile(uri, mode)

    override fun getType(uri: Uri): String? = storage.getType(uri)

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0

    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?) = 0
}
