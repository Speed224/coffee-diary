package dev.speed224.coffeediary

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

internal const val CHANNEL_ID = "rating_reminders"
internal const val NOTIFICATION_ID = 1
internal const val EXTRA_BREW_ID = "coffee_diary.reminderBrewId"
private const val PERMISSION_REQUEST = 4711

/** Creates the notification channel [channelId] (idempotent; updates its name). */
fun ensureReminderChannel(context: Context, name: String, channelId: String = CHANNEL_ID) {
    val manager = context.getSystemService(NotificationManager::class.java)
    manager.createNotificationChannel(
        NotificationChannel(channelId, name, NotificationManager.IMPORTANCE_DEFAULT),
    )
}

/** Explicit broadcast intent of the alarm of [id]; the data URI makes it unique per id. */
private fun alarmIntent(context: Context, id: String) =
    Intent(context, ReminderReceiver::class.java).setData(Uri.parse("coffeediary://reminder/$id"))

/** Platform side of `coffee_diary/reminders` (ADR-0017). */
class ReminderChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "coffee_diary/reminders")
    private var pendingTap: String? = null
    private var pendingPermission: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(::onCall)
    }

    /** Stores the brew id of a tapped notification and tells Dart. */
    fun readTap(intent: Intent?) {
        val id = intent?.getStringExtra(EXTRA_BREW_ID) ?: return
        intent.removeExtra(EXTRA_BREW_ID)
        pendingTap = id
        channel.invokeMethod("tapped", null)
    }

    fun onPermissionResult(requestCode: Int) {
        if (requestCode != PERMISSION_REQUEST) return
        val result = pendingPermission ?: return
        pendingPermission = null
        result.success(areEnabled())
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "schedule" -> {
                schedule(call)
                result.success(null)
            }
            "cancel" -> {
                cancel(call.argument<String>("id")!!)
                result.success(null)
            }
            "areEnabled" -> result.success(areEnabled())
            "request" -> request(result)
            "openSettings" -> {
                openSettings()
                result.success(null)
            }
            "takeTap" -> {
                result.success(pendingTap)
                pendingTap = null
            }
            else -> result.notImplemented()
        }
    }

    private fun schedule(call: MethodCall) {
        val id = call.argument<String>("id")!!
        val atMs = call.argument<Number>("atMs")!!.toLong()
        val channelName = call.argument<String>("channelName")!!
        // Alarms of older builds and rating reminders carry no channel id.
        val channelId = call.argument<String>("channelId") ?: CHANNEL_ID
        ensureReminderChannel(activity, channelName, channelId)
        val intent = alarmIntent(activity, id)
            .putExtra("id", id)
            .putExtra("title", call.argument<String>("title"))
            .putExtra("body", call.argument<String>("body"))
            .putExtra("channelName", channelName)
            .putExtra("channelId", channelId)
        val pending = PendingIntent.getBroadcast(
            activity, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        // Inexact on purpose: no exact-alarm permission needed.
        activity.getSystemService(AlarmManager::class.java)
            .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pending)
    }

    private fun cancel(id: String) {
        val pending = PendingIntent.getBroadcast(
            activity, 0, alarmIntent(activity, id),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_NO_CREATE,
        )
        if (pending != null) {
            activity.getSystemService(AlarmManager::class.java).cancel(pending)
            pending.cancel()
        }
        activity.getSystemService(NotificationManager::class.java).cancel(id, NOTIFICATION_ID)
    }

    private fun areEnabled(): Boolean {
        val manager = activity.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun request(result: MethodChannel.Result) {
        when {
            areEnabled() -> result.success(true)
            Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU -> result.success(false)
            pendingPermission != null -> result.success(false)
            else -> {
                pendingPermission = result
                activity.requestPermissions(
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS), PERMISSION_REQUEST,
                )
            }
        }
    }

    private fun openSettings() {
        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        activity.startActivity(intent)
    }
}
