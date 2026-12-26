package io.github.prizraknight.kitsune.vpn

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import android.provider.Settings
import android.util.Log
import java.io.File
import java.io.IOException

/**
 * Brings the VPN back after its process has died.
 *
 * Android restarts the process of a sticky service, but stops the service again before it can become
 * a foreground one, because by then the app counts as idle. So the process checks for itself whether
 * a session was on, and starts the service anew.
 */
object Recovery {
    private const val TAG = "KitsuneRecovery"
    private const val LIMIT = 3
    private const val WINDOW_MS = 10 * 60_000L

    /** Remembers that a session is on. */
    fun arm(context: Context) {
        if (!marker(context).exists()) save(context, emptyList())
    }

    /** Forgets the session, because it has ended as intended. */
    fun disarm(context: Context) {
        marker(context).delete()
    }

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
