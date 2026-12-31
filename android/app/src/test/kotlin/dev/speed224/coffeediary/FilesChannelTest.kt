package dev.speed224.coffeediary

import android.app.Activity
import android.content.Intent
import android.content.pm.ProviderInfo
import android.net.Uri
import android.os.Looper
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.FlutterException
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.nio.ByteBuffer
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

private const val LOCAL = "com.android.externalstorage.documents"
private const val CLOUD = "com.example.cloud.documents"
private const val FOLDER = "Coffee Diary"
private const val BACKUP = "backup.zip"

/** The backup folder of `coffee_diary/files` (ADR-0036, ADR-0053), called as Dart does. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], application = android.app.Application::class)
class FilesChannelTest {
    @get:Rule
    val temp = TemporaryFolder()

    private lateinit var activity: Activity
    private lateinit var channel: FilesChannel
    private lateinit var handler: BinaryMessenger.BinaryMessageHandler
    private lateinit var storage: FakeStorage

    /** The picked folder, the backup file in it and the new backup Dart prepared. */
    private lateinit var picked: File
    private val backup get() = File(picked, "$FOLDER/$BACKUP")
    private lateinit var fresh: File

    private val both = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION

    @Before
    fun setUp() {
        activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        channel = FilesChannel(
            activity,
            object : BinaryMessenger {
                override fun send(channel: String, message: ByteBuffer?) = Unit

                override fun send(
                    channel: String,
                    message: ByteBuffer?,
                    callback: BinaryMessenger.BinaryReply?,
                ) = Unit

                override fun setMessageHandler(
                    channel: String,
                    handler: BinaryMessenger.BinaryMessageHandler?,
                ) {
                    handler?.let { this@FilesChannelTest.handler = it }
                }
            },
        )
        picked = temp.newFolder("picked")
        fresh = File(activity.cacheDir, BACKUP).apply { writeText("new backup") }
        storage = mount(LOCAL)
    }

    private fun mount(authority: String): FakeStorage {
        val info = ProviderInfo().apply {
            this.authority = authority
            exported = true
            grantUriPermissions = true
            readPermission = android.Manifest.permission.MANAGE_DOCUMENTS
            writePermission = android.Manifest.permission.MANAGE_DOCUMENTS
        }
        val storage = FakeStorage().also {
            it.attachInfo(activity, info)
            it.root = picked
        }
        Robolectric.buildContentProvider(StorageGateway::class.java).create(info).get().storage = storage
        return storage
    }

    private fun tree(authority: String = LOCAL): Uri = DocumentsContract.buildTreeDocumentUri(authority, "root")

    private fun grant(uri: Uri = tree()) =
        activity.contentResolver.takePersistableUriPermission(uri, both)

    /** Starts a call; the returned function waits for its answer. */
    private fun start(method: String, vararg args: Pair<String, Any?>): () -> Any? {
        var reply: ByteBuffer? = null
        val message = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall(method, mapOf(*args)))
        message.flip()
        handler.onMessage(message) { reply = it }
        return {
            val end = System.nanoTime() + 5_000_000_000
            while (reply == null && System.nanoTime() < end) {
                shadowOf(Looper.getMainLooper()).idle()
                Thread.sleep(1)
            }
            StandardMethodCodec.INSTANCE.decodeEnvelope(reply!!.apply { flip() })
        }
    }

    /** As Dart does: the names are the native defaults. */
    private fun write() = start("writeBackup", "path" to fresh.path, "ref" to tree().toString())()

    private fun read(to: File) = start(
        "readBackup", "path" to to.path, "ref" to tree().toString(), "fileName" to BACKUP, "folderName" to FOLDER,
    )()

    /** Picks [uri] in the folder picker that "chooseBackupLocation" opens. */
    private fun choose(uri: Uri? = tree(), flags: Int = both): Any? {
        val answer = start("chooseBackupLocation", "fileName" to BACKUP, "folderName" to FOLDER)
        val request = shadowOf(activity).nextStartedActivityForResult
        assertEquals(Intent.ACTION_OPEN_DOCUMENT_TREE, request.intent.action)
        val data = uri?.let { Intent().setData(it).addFlags(flags) }
        val code = if (uri == null) Activity.RESULT_CANCELED else Activity.RESULT_OK
        assertTrue(channel.onActivityResult(request.requestCode, code, data))
        return answer()
    }

    private fun oldBackup(text: String = "a longer old backup") {
        backup.parentFile!!.mkdir()
        backup.writeText(text)
    }

    private fun status(value: String) = mapOf("status" to value)

    private fun granted() = activity.contentResolver.persistedUriPermissions.map { it.uri }

    // writeBackup

    @Test
    fun `a backup creates the folder and the file`() {
        grant()
        assertEquals(status("ok"), write())
        assertEquals("new backup", backup.readText())
    }

    @Test
    fun `a shorter backup replaces the old one whole`() {
        grant()
        oldBackup()
        assertEquals(status("ok"), write())
        assertEquals("new backup", backup.readText())
        assertEquals(listOf(BACKUP), backup.parentFile!!.list()!!.toList())
    }

    @Test
    fun `a picked folder already named Coffee Diary is used as it is`() {
        picked = temp.newFolder(FOLDER)
        storage.root = picked
        grant()
        assertEquals(status("ok"), write())
        assertEquals("new backup", File(picked, BACKUP).readText())
        assertEquals(1, picked.list()!!.size)
    }

    @Test
    fun `a provider that refuses mode wt gets rwt`() {
        grant()
        oldBackup()
        storage.refusedMode = "wt"
        assertEquals(status("ok"), write())
        assertEquals("new backup", backup.readText())
        assertEquals(listOf("wt", "rwt"), storage.openedModes)
    }

    @Test
    fun `without the grant nothing is written`() {
        oldBackup("old")
        assertEquals(status("unavailable"), write())
        assertEquals("old", backup.readText())
    }

    @Test
    fun `a location that refuses the file is unavailable`() {
        grant()
        storage.refuseCreate = true
        assertEquals(status("unavailable"), write())
        storage.refuseCreate = false
        storage.failOpen = true
        assertEquals(status("unavailable"), write())
    }

    @Test
    fun `a new backup that is gone leaves the old one`() {
        grant()
        oldBackup("old")
        fresh.delete()
        assertEquals(status("unavailable"), write())
        assertEquals("old", backup.readText())
    }

    @Test
    fun `a write that breaks is a failure`() {
        grant()
        oldBackup("old")
        storage.broken = true
        assertEquals(status("failed"), write())
    }

    @Test
    fun `a missing argument is an error, not a crash`() {
        val error = assertThrows(FlutterException::class.java) { start("writeBackup", "path" to fresh.path)() }
        assertEquals("bad_args", error.code)
    }

    // chooseBackupLocation

    @Test
    fun `an empty folder is prepared and kept`() {
        val reply = choose() as Map<*, *>
        assertEquals(tree().toString(), reply["ref"])
        assertNull(reply["existing"])
        assertTrue((reply["label"] as String).endsWith("picked \u203a $FOLDER"))
        assertEquals(0L, backup.length())
        assertEquals(listOf(tree()), granted())
        assertEquals(status("ok"), write())
    }

    @Test
    fun `a backup already there is reported and left untouched`() {
        oldBackup("old")
        backup.setLastModified(1_700_000_000_000)
        val reply = choose() as Map<*, *>
        assertEquals(mapOf("size" to 3, "modified" to 1_700_000_000_000), reply["existing"])
        assertEquals("old", backup.readText())
    }

    @Test
    fun `an empty file is no backup on the phone, but may be one in the cloud`() {
        oldBackup("")
        assertNull((choose() as Map<*, *>)["existing"])
        mount(CLOUD)
        val existing = (choose(tree(CLOUD)) as Map<*, *>)["existing"] as Map<*, *>
        assertNull(existing["size"])
    }

    @Test
    fun `what the provider cannot tell counts as a backup`() {
        val unknown = mapOf("size" to null, "modified" to null)
        // The listing of the folder is not complete yet.
        backup.parentFile!!.mkdir()
        storage.loading = true
        assertEquals(unknown, (choose() as Map<*, *>)["existing"])
        assertFalse(backup.exists())
        storage.loading = false
        // The listing misses a file the provider then refuses to overwrite: the stray copy goes.
        oldBackup("old")
        storage.hidden = BACKUP
        assertEquals(unknown, (choose() as Map<*, *>)["existing"])
        assertEquals(listOf(BACKUP), backup.parentFile!!.list()!!.toList())
        assertEquals("old", backup.readText())
        // The listing misses the whole folder, still loading or not.
        storage.hidden = FOLDER
        assertEquals(unknown, (choose() as Map<*, *>)["existing"])
        storage.loading = true
        assertEquals(unknown, (choose() as Map<*, *>)["existing"])
        storage.loading = false
        assertEquals(listOf(FOLDER), picked.list()!!.toList())
        assertEquals("old", backup.readText())
        // The file is there, its size and date are not known.
        storage.hidden = null
        storage.unknownSize = true
        assertEquals(unknown, (choose() as Map<*, *>)["existing"])
    }

    @Test
    fun `a refused folder gives the grant back, unless it was already in use`() {
        storage.refuseCreate = true
        val error = assertThrows(FlutterException::class.java) { choose() }
        assertEquals("notPersistable", error.code)
        assertEquals(emptyList<Uri>(), granted())
        grant()
        assertThrows(FlutterException::class.java) { choose() }
        assertEquals(listOf(tree()), granted())
    }

    @Test
    fun `a read-only folder is refused, a cancelled pick answers null`() {
        val error = assertThrows(FlutterException::class.java) {
            choose(flags = Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        assertEquals("notPersistable", error.code)
        assertEquals(emptyList<Uri>(), granted())
        assertNull(choose(uri = null))
    }

    @Test
    fun `a second picker is refused while one is open`() {
        start("chooseBackupLocation")
        val error = assertThrows(FlutterException::class.java) { start("openFile")() }
        assertEquals("busy", error.code)
    }

    // readBackup

    @Test
    fun `a restore copies the backup and leaves it in place`() {
        val bytes = ByteArray(200_000) { it.toByte() }
        oldBackup()
        backup.writeBytes(bytes)
        val target = File(activity.cacheDir, "restore.zip")
        assertNull(read(target))
        assertArrayEquals(bytes, target.readBytes())
        assertArrayEquals(bytes, backup.readBytes())
        assertFalse(File(target.path + ".part").exists())
    }

    @Test
    fun `a restore that breaks leaves nothing behind`() {
        oldBackup("old")
        storage.broken = true
        val target = File(activity.cacheDir, "restore.zip").apply { writeText("before") }
        val error = assertThrows(FlutterException::class.java) { read(target) }
        assertEquals("io", error.code)
        assertEquals("before", target.readText())
        assertFalse(File(target.path + ".part").exists())
    }

    @Test
    fun `a restore never creates a folder nor leaves the cache`() {
        val missing = assertThrows(FlutterException::class.java) { read(File(activity.cacheDir, "r.zip")) }
        assertEquals("io", missing.code)
        assertEquals(0, picked.list()!!.size)
        oldBackup("old")
        val outside = File(activity.filesDir, "r.zip")
        val refused = assertThrows(FlutterException::class.java) { read(outside) }
        assertEquals("bad_args", refused.code)
        assertFalse(outside.exists())
    }
}
