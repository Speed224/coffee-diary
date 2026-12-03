package dev.speed224.coffeediary

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Target of the static "New brew" shortcut (ADR-0045). The launcher starts a
 * static shortcut with NEW_TASK | CLEAR_TASK, which would wipe a running
 * MainActivity and an unsaved form. This no-UI activity takes that launch in
 * its own throwaway task and forwards to MainActivity without CLEAR_TASK:
 * a running app is brought to front with its stack (onNewIntent), a stopped
 * one starts (configureFlutterEngine). Either way LaunchChannel reads the
 * action.
 */
class ShortcutTrampolineActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val action = when (intent?.action) {
            ACTION_NEW_BREW -> "newBrew"
            else -> null
        }
        if (action != null && savedInstanceState == null) {
            startActivity(
                Intent(this, MainActivity::class.java)
                    .putExtra(EXTRA_LAUNCH_ACTION, action)
                    .addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_SINGLE_TOP or
                            Intent.FLAG_ACTIVITY_REORDER_TO_FRONT,
                    ),
            )
        }
        finish()
    }
}
