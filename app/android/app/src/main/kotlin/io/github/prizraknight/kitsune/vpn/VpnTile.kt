package io.github.prizraknight.kitsune.vpn

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import io.github.prizraknight.kitsune.MainActivity
import io.github.prizraknight.kitsune.R

/** Quick settings tile that turns the VPN on and off. It lives in the VPN process and reads its state. */
class VpnTile : TileService() {
    override fun onStartListening() = update()

    override fun onClick() {
        if (KitsuneVpnService.latest.isOn) {
            KitsuneVpnService.stop(this)
            return
        }
        val spec = SessionSpec.load(this)
        if (spec == null || spec.tun && VpnService.prepare(this) != null) openApp() else KitsuneVpnService.start(this)
    }

    private fun update() {
        val tile = qsTile ?: return
        val status = KitsuneVpnService.latest
        tile.state = if (status.isOn) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.label = getString(R.string.app_name)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            tile.subtitle = getString(
                when {
                    status.isProtected -> R.string.vpn_connected
                    status.isOn -> R.string.vpn_connecting
                    else -> R.string.vpn_off
                },
            )
        }
        tile.updateTile()
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    private fun openApp() {
        val intent = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startActivityAndCollapse(PendingIntent.getActivity(this, 1, intent, PendingIntent.FLAG_IMMUTABLE))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }

    companion object {
        fun refresh(context: Context) = requestListeningState(context, ComponentName(context, VpnTile::class.java))
    }
}
