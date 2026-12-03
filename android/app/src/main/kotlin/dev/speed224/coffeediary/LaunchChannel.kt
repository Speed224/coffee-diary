package dev.speed224.coffeediary

import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Intent action of the static "New brew" shortcut (res/xml/shortcuts.xml). */
internal const val ACTION_NEW_BREW = "dev.speed224.coffeediary.NEW_BREW"

/**
 * Platform side of `coffee_diary/launch` (ADR-0045): keeps the action of a
 * home-screen shortcut until Dart takes it, and tells Dart one is waiting.
 * The wire values are the Dart `LaunchAction` names.
 */
class LaunchChannel(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "coffee_diary/launch")
    private var pending: String? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "take" -> {
                    result.success(pending)
                    pending = null
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Stores the action of a shortcut [intent] (then clears it there) and tells Dart. */
    fun read(intent: Intent?) {
        val action = when (intent?.action) {
            ACTION_NEW_BREW -> "newBrew"
            else -> return
        }
        intent.action = Intent.ACTION_MAIN
        pending = action
        channel.invokeMethod("launched", null)
    }

    /** Forgets a shortcut [intent] that was already handled (recreate, Recents). */
    fun drop(intent: Intent?) {
        if (intent?.action == ACTION_NEW_BREW) intent.action = Intent.ACTION_MAIN
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }
}
