package dev.speed224.coffeediary

import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Intent action of the static "New brew" shortcut (res/xml/shortcuts.xml). */
internal const val ACTION_NEW_BREW = "dev.speed224.coffeediary.NEW_BREW"

/** Extra on the MainActivity intent: the Dart `LaunchAction` name to open. */
internal const val EXTRA_LAUNCH_ACTION = "coffee_diary.launchAction"

/**
 * Platform side of `coffee_diary/launch` (ADR-0045): keeps the action of a
 * home-screen shortcut until Dart takes it, and tells Dart one is waiting.
 * [ShortcutTrampolineActivity] puts the action on the MainActivity intent as
 * [EXTRA_LAUNCH_ACTION].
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

    /** Stores the action of [intent] (then removes it there) and tells Dart. */
    fun read(intent: Intent?) {
        val action = intent?.getStringExtra(EXTRA_LAUNCH_ACTION) ?: return
        intent.removeExtra(EXTRA_LAUNCH_ACTION)
        pending = action
        channel.invokeMethod("launched", null)
    }

    /** Forgets the action of an [intent] that was already handled (recreate, Recents). */
    fun drop(intent: Intent?) {
        intent?.removeExtra(EXTRA_LAUNCH_ACTION)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }
}
