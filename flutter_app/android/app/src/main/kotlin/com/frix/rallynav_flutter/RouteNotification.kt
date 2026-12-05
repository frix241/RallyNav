package com.frix.rallynav_flutter

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build

internal class RouteNotification(private val activity: MainActivity) {
    private val manager = activity.getSystemService(NotificationManager::class.java)
    private var latest: Pair<String, String>? = null
    private var requested = false

    fun permission() {
        if (Build.VERSION.SDK_INT >= 33 &&
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED &&
            !requested
        ) {
            requested = true
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 6036)
        }
    }

    fun update(title: String?, detail: String?) {
        val state = title?.let { it to detail.orEmpty() }
        if (state == null) {
            latest = null
            manager.cancel(6036)
            return
        }
        if (latest == state || !manager.areNotificationsEnabled()) return
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel("route", "Indicaciones de ruta", NotificationManager.IMPORTANCE_LOW))
        }
        val open = PendingIntent.getActivity(activity, 0,
            Intent(activity, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(activity, "route")
            else Notification.Builder(activity)
        val notification = builder.setSmallIcon(android.R.drawable.ic_dialog_map)
            .setContentTitle(state.first)
            .setContentText(state.second)
            .setStyle(Notification.BigTextStyle().bigText(state.second))
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setContentIntent(open)
            .build()
        try {
            manager.notify(6036, notification)
            latest = state
        } catch (_: SecurityException) {
            // Android can revoke permission while a route is active.
        }
    }
}
