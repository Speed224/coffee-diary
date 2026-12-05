package dev.speed224.coffeediary

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Posts the "How was the coffee?" notification when the alarm fires (ADR-0017). */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra("id") ?: return
        val channelId = intent.getStringExtra("channelId") ?: CHANNEL_ID
        ensureReminderChannel(context, intent.getStringExtra("channelName") ?: channelId, channelId)
        // No data URI: Flutter's deep-link handling would read it as a route.
        val open = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(EXTRA_BREW_ID, id)
        val content = PendingIntent.getActivity(
            context, id.hashCode(), open, PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = Notification.Builder(context, channelId)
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
