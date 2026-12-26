package io.github.prizraknight.kitsune.vpn

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.VpnService

/** Connects after a reboot or an update of the app if the user asked for it. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED && intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        val spec = SessionSpec.load(context) ?: return
        if (spec.startOnBoot && (!spec.tun || VpnService.prepare(context) == null)) KitsuneVpnService.start(context)
    }
}
