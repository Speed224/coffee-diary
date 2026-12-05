package dev.speed224.coffeediary

import android.content.Intent
import android.content.res.Resources
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var reminders: ReminderChannel? = null
    private var files: FilesChannel? = null
    private var photos: PhotosChannel? = null
    private var ocr: OcrChannel? = null
    private var timerCues: TimerCuesChannel? = null
    private var speech: SpeechChannel? = null
    private var googleAuth: GoogleAuthChannel? = null
    private var launch: LaunchChannel? = null

    private var recreated = false

    override fun onCreate(savedInstanceState: Bundle?) {
        recreated = savedInstanceState != null
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "coffee_diary/screen")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "keepAwake" -> {
                        val on = call.arguments as? Boolean ?: false
                        if (on) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    "splashTheme" -> {
                        setSplashTheme(call.arguments as? String)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        files = FilesChannel(this, messenger)
        photos = PhotosChannel(this, messenger)
        ocr = OcrChannel(messenger)
        timerCues = TimerCuesChannel(this, messenger)
        speech = SpeechChannel(this, messenger)
        googleAuth = GoogleAuthChannel(this, messenger)
        val channel = ReminderChannel(this, messenger)
        reminders = channel
        val shortcuts = LaunchChannel(messenger)
        launch = shortcuts
        // Cold start: the notification or home-screen shortcut that launched
        // the activity. Not when the activity is recreated or relaunched from
        // Recents: the same intent would deliver an already handled tap again.
        val stale = recreated ||
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (stale) {
            intent.removeExtra(EXTRA_BREW_ID)
            shortcuts.drop(intent)
        } else {
            channel.readTap(intent)
            shortcuts.read(intent)
        }
        setIntent(intent)
    }

    /**
     * Android 13+: the splash of the next launches follows the app theme
     * ("light" / "dark"); anything else resets it to follow the system.
     * Older versions always follow the system (DESIGN.md).
     */
    private fun setSplashTheme(mode: String?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        splashScreen.setSplashScreenTheme(
            when (mode) {
                "light" -> R.style.LaunchTheme_Light
                "dark" -> R.style.LaunchTheme_Dark
                else -> Resources.ID_NULL
            },
        )
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        reminders = null
        files?.dispose()
        files = null
        photos?.dispose()
        photos = null
        ocr?.dispose()
        ocr = null
        timerCues?.dispose()
        timerCues = null
        speech?.dispose()
        speech = null
        googleAuth?.dispose()
        googleAuth = null
        launch?.dispose()
        launch = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // Warm start: singleTop delivers the tap or the shortcut here.
        reminders?.readTap(intent)
        launch?.read(intent)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        reminders?.onPermissionResult(requestCode)
    }

    /** The one place activity results arrive; each channel claims its own request codes. */
    @Deprecated("FlutterActivity is not a ComponentActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val claimed = files?.onActivityResult(requestCode, resultCode, data) == true ||
            photos?.onActivityResult(requestCode, resultCode, data) == true ||
            googleAuth?.onActivityResult(requestCode, resultCode, data) == true
        if (claimed) return
        super.onActivityResult(requestCode, resultCode, data)
    }
}
