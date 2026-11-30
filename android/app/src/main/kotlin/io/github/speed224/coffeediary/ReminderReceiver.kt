package io.github.speed224.coffeediary

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

private const val CHANNEL_ID = "rating_reminders"
private const val NOTIFICATION_ID = 1
private const val EXTRA_BREW_ID = "coffee_diary.reminderBrewId"

/** Posts the "How was the coffee?" notification when the alarm fires (ADR-0017). */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra("id") ?: return
        ensureReminderChannel(context, intent.getStringExtra("channelName") ?: CHANNEL_ID)
        // No data URI: Flutter's deep-link handling would read it as a route.
        val open = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(EXTRA_BREW_ID, id)
        val content = PendingIntent.getActivity(
            context, id.hashCode(), open, PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_reminder)
            .setContentTitle(intent.getStringExtra("title"))
            .setContentText(intent.getStringExtra("body"))
            .setCategory(Notification.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setContentIntent(content)
            .build()
        context.getSystemService(NotificationManager::class.java)
            .notify(id, NOTIFICATION_ID, notification)
    }
}
