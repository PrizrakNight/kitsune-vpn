package io.github.prizraknight.kitsune.vpn

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import io.github.prizraknight.kitsune.MainActivity
import io.github.prizraknight.kitsune.R
import java.util.Locale

/** The ongoing notification of the VPN service. */
class VpnNotification(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    init {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val name = context.getString(R.string.vpn_channel)
            val channel = NotificationChannel(CHANNEL_ID, name, NotificationManager.IMPORTANCE_LOW)
            channel.setShowBadge(false)
            manager.createNotificationChannel(channel)
        }
    }

    private var shown: List<Any?> = emptyList()

    /** Updates the notification if it would look different. */
    fun show(status: VpnStatus, server: String, showSpeed: Boolean) {
        val look = listOf(title(status), server, text(status, showSpeed), status.since)
        if (look == shown) return
        manager.notify(ID, build(status, server, showSpeed))
        shown = look
    }

    fun build(status: VpnStatus, server: String, showSpeed: Boolean): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val title = context.getString(title(status))
        builder
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(if (server.isEmpty()) title else "$title · $server")
            .setContentIntent(openApp())
            .setCategory(Notification.CATEGORY_SERVICE)
            .setVisibility(Notification.VISIBILITY_SECRET)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(action(R.string.vpn_disconnect, stop()))
            .addAction(action(R.string.vpn_change_server, openApp(MainActivity.OPEN_SERVERS)))
        text(status, showSpeed)?.let(builder::setContentText)
        if (status.since > 0) builder.setWhen(status.since).setUsesChronometer(true) else builder.setShowWhen(false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return builder.build()
    }

    private fun text(status: VpnStatus, showSpeed: Boolean): String? = when {
        status.isProtected && showSpeed -> "↓ ${speed(status.down)}   ↑ ${speed(status.up)}"
        status.error != null -> context.getString(R.string.vpn_blocked)
        else -> null
    }

    private fun title(status: VpnStatus): Int = when {
        status.state == VpnStatus.State.FAILED -> R.string.vpn_failed
        status.phase == "connected" -> R.string.vpn_connected
        status.phase == "reconnecting" -> R.string.vpn_reconnecting
        status.phase == "offline" -> R.string.vpn_offline
        else -> R.string.vpn_connecting
    }

    private fun speed(bytes: Long): String {
        val megabits = bytes * 8 / 1e6
        return context.getString(R.string.vpn_speed, String.format(Locale.getDefault(), "%.1f", megabits))
    }

    private fun action(title: Int, intent: PendingIntent): Notification.Action =
        Notification.Action.Builder(null as Icon?, context.getString(title), intent).build()

    private fun openApp(action: String? = null): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP).setAction(action)
        return PendingIntent.getActivity(context, 0, intent, FLAGS)
    }

    private fun stop(): PendingIntent =
        PendingIntent.getService(context, 0, KitsuneVpnService.intent(context, KitsuneVpnService.ACTION_STOP), FLAGS)

    companion object {
        const val ID = 2
        private const val CHANNEL_ID = "vpn"
        private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    }
}
