package io.github.prizraknight.kitsune.vpn

import android.app.ActivityManager
import android.app.AlarmManager
import android.app.ApplicationExitInfo
import android.app.PendingIntent
import android.content.Context
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import java.io.File
import java.io.IOException

/**
 * Brings the VPN back after its process has died, because a sticky service alone is not enough.
 *
 * Some versions of Android restart the process, but stop the service again before it can become a
 * foreground one, as the app counts as idle by then. For them the process checks for itself whether
 * a session was on. Others do not restart the process at all. For them there is an alarm, which a
 * running session keeps putting off, so it goes off only if the session is gone. It does not wake
 * the phone up, and Android cancels it when the user stops the app by force.
 */
object Recovery {
    private const val TAG = "KitsuneRecovery"
    private const val LIMIT = 3
    private const val WINDOW_MS = 10 * 60_000L

    /** Delays of the alarm while the screen is on and off; the service postpones it well before that. */
    private const val ALARM_MS = 20_000L
    private const val IDLE_ALARM_MS = 75_000L

    /** Remembers that a session is on. */
    fun arm(context: Context) {
        if (!marker(context).exists()) save(context, emptyList())
        postpone(context, screenOn = true)
    }

    /** Puts the alarm off; a running session has to do it all the time. */
    fun postpone(context: Context, screenOn: Boolean) {
        val manager = context.getSystemService(AlarmManager::class.java)
        val time = SystemClock.elapsedRealtime() + if (screenOn) ALARM_MS else IDLE_ALARM_MS
        try {
            manager.setExact(AlarmManager.ELAPSED_REALTIME, time, alarm(context))
        } catch (_: SecurityException) {
            manager.set(AlarmManager.ELAPSED_REALTIME, time, alarm(context))
        }
    }

    /** Forgets the session, because it has ended as intended. */
    fun disarm(context: Context) {
        marker(context).delete()
        context.getSystemService(AlarmManager::class.java).cancel(alarm(context))
    }

    /** Whether a session should be on. */
    fun isArmed(context: Context): Boolean = marker(context).exists()

    /** Starts the service if its process died in the middle of a session. */
    fun onProcessStart(context: Context) {
        val lines = try {
            marker(context).readLines()
        } catch (_: IOException) {
            return
        }
        val now = System.currentTimeMillis()
        val attempts = lines.drop(1).mapNotNull(String::toLongOrNull).filter { now - it in 0..WINDOW_MS }
        if (lines.firstOrNull() != boot(context) || attempts.size >= LIMIT || wasStoppedByUser(context)) {
            disarm(context)
            return
        }
        save(context, attempts + now)
        try {
            KitsuneVpnService.start(context)
        } catch (e: IllegalStateException) {
            Log.w(TAG, "Android does not let the VPN start again", e)
        }
    }

    private fun alarm(context: Context): PendingIntent {
        val intent = KitsuneVpnService.intent(context, KitsuneVpnService.ACTION_RECOVER)
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            PendingIntent.getForegroundService(context, 0, intent, flags)
        } else {
            PendingIntent.getService(context, 0, intent, flags)
        }
    }

    private fun save(context: Context, attempts: List<Long>) = try {
        marker(context).writeText((listOf(boot(context)) + attempts).joinToString("\n"))
    } catch (e: IOException) {
        Log.w(TAG, "Could not remember the session", e)
    }

    private fun wasStoppedByUser(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return false
        val last = context.getSystemService(ActivityManager::class.java)
            .getHistoricalProcessExitReasons(context.packageName, 0, 0)
            .firstOrNull { it.processName.endsWith(":vpn") }
        return last?.reason == ApplicationExitInfo.REASON_USER_REQUESTED
    }

    /** Tells one run of the system from another: after a reboot the usual rules apply. */
    private fun boot(context: Context): String =
        Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, 0).toString()

    private fun marker(context: Context) = File(context.filesDir, "vpn-session")
}
