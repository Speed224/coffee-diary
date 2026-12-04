package dev.speed224.coffeediary

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle

/**
 * No-UI entry for everything that opens the app from outside (ADR-0045,
 * ADR-0050): the static "New brew" shortcut and the verified App Link of a
 * coffee import link (through the exported alias `.CoffeeLinkActivity`).
 *
 * The launcher starts a shortcut with NEW_TASK | CLEAR_TASK, and chat apps or
 * browsers start links with flags of their own; either would wipe a running
 * MainActivity and an unsaved form. This activity takes that launch in its own
 * throwaway task and forwards to MainActivity with fixed flags and no data URI:
 * a running app is brought to front with its stack (onNewIntent), a stopped one
 * starts (configureFlutterEngine). Either way LaunchChannel reads the extras.
 */
class LaunchTrampolineActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val forward = if (savedInstanceState == null) forwardIntent() else null
        if (forward != null) startActivity(forward)
        finish()
    }

    private fun forwardIntent(): Intent? {
        val main = Intent(this, MainActivity::class.java)
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_REORDER_TO_FRONT,
            )
        return when (intent?.action) {
            ACTION_NEW_BREW -> main.putExtra(EXTRA_LAUNCH_ACTION, "newBrew")
            Intent.ACTION_VIEW -> {
                val link = coffeeLink() ?: return null
                main.putExtra(EXTRA_LAUNCH_ACTION, "openLink")
                    .putExtra(EXTRA_LAUNCH_LINK, link)
            }
            else -> null
        }
    }

    /**
     * The coffee link of a VIEW intent, or null when it is not ours. An `intent:` URL of the web
     * page cannot carry a data fragment, so it sends it as the [EXTRA_FRAGMENT] string extra.
     */
    private fun coffeeLink(): String? {
        val data: Uri = intent?.data ?: return null
        val path = data.path ?: return null
        if (data.scheme != "https" || data.host != LINK_HOST || path != LINK_PATH && path != "$LINK_PATH/") {
            return null
        }
        val fragment = data.fragment ?: intent?.getStringExtra(EXTRA_FRAGMENT)
        val link = if (data.fragment == null && fragment != null) "$data#$fragment" else data.toString()
        return if (link.length > MAX_LINK_LENGTH) null else link
    }

    private companion object {
        const val LINK_HOST = "speed224.dev"
        const val LINK_PATH = "/coffee-diary/c"
        const val EXTRA_FRAGMENT = "coffee_diary.fragment"
        const val MAX_LINK_LENGTH = 4096
    }
}
