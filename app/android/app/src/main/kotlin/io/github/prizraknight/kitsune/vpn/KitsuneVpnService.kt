package io.github.prizraknight.kitsune.vpn

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.Network
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Message
import android.os.Messenger
import android.os.ParcelFileDescriptor
import android.os.PowerManager
import android.os.RemoteException
import android.os.SystemClock
import android.util.Log
import io.github.prizraknight.kitsune.core.bridge.Bridge
import io.github.prizraknight.kitsune.core.bridge.Listener
import io.github.prizraknight.kitsune.core.bridge.Tunnel
import io.github.prizraknight.kitsune.vpn.VpnStatus.State
import org.json.JSONObject

/**
 * Owns the VPN session. It runs in a process of its own, so closing the app or a failure in it does
 * not affect the connection, and it needs only the stored [SessionSpec] to connect.
 *
 * All the work happens on one background thread; the service callbacks only post to it.
 */
class KitsuneVpnService : VpnService() {
    private val thread = HandlerThread("vpn").apply { start() }
    private val worker = Handler(thread.looper, ::onMessage)
    private val messenger = Messenger(worker)
    private val clients = mutableListOf<Messenger>()

    private lateinit var notification: VpnNotification
    private lateinit var network: NetworkWatcher
    private lateinit var usage: UsageStore

    private var spec: SessionSpec? = null
    private var tun: ParcelFileDescriptor? = null
    private var tunnel: Tunnel? = null
    private var status = VpnStatus(State.OFF)
    private var screenOn = true
    private var usageServer = ""
    private var usageDown = 0L
    private var usageUp = 0L
    private var usageSavedAt = 0L
    private var alarmPutOffAt = 0L

    private val ticker = object : Runnable {
        override fun run() {
            refresh()
            if (tunnel != null) worker.postDelayed(this, if (screenOn) TICK_MS else IDLE_TICK_MS)
        }
    }

    private val screen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val on = intent.action == Intent.ACTION_SCREEN_ON
            worker.post {
                screenOn = on
                alarmPutOffAt = 0
                tunnel?.setInteractive(on)
                scheduleTicks()
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        notification = VpnNotification(this)
        usage = UsageStore(this)
        network = NetworkWatcher(this, worker, ::onNetworkChanged)
        screenOn = getSystemService(PowerManager::class.java).isInteractive
        val filter = IntentFilter(Intent.ACTION_SCREEN_ON).apply { addAction(Intent.ACTION_SCREEN_OFF) }
        registerReceiver(screen, filter)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Android requires the notification within seconds of every start, even of one that ends at once.
        if (!enterForeground()) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (intent?.action == ACTION_STOP) {
            worker.post { disconnect() }
            return START_NOT_STICKY
        }
        if (intent?.action == ACTION_RECOVER) {
            worker.post { recover() }
            return START_STICKY
        }
        // A start without an action comes from Android itself: always-on VPN or a restart after a crash.
        worker.post { connect() }
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? =
        if (intent?.action == ACTION_BIND) messenger.binder else super.onBind(intent)

    override fun onRevoke() {
        worker.post { disconnect() }
    }

    override fun onDestroy() {
        unregisterReceiver(screen)
        worker.post {
            release()
            thread.quitSafely()
        }
        super.onDestroy()
    }

    /** Returns `false` if Android does not let the service start from the background. */
    private fun enterForeground(): Boolean = try {
        val shown = notification.build(status, serverName(), spec?.showSpeed == true)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(VpnNotification.ID, shown, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(VpnNotification.ID, shown)
        }
        true
    } catch (e: IllegalStateException) {
        Log.w(TAG, "The service may not start now", e)
        false
    }

    /** Connects again if the previous process died, and only then. */
    private fun recover() {
        when {
            tunnel != null -> Recovery.postpone(this, screenOn)
            Recovery.isArmed(this) -> connect()
            status.state != State.STARTING -> disconnect()
        }
    }

    /**
     * Connects with the stored session. When a session is running already it is replaced: the new
     * interface appears before the old one goes away, so nothing leaks in between.
     */
    private fun connect() {
        val next = SessionSpec.load(this)
        if (next == null || next.tun && prepare(this) != null) {
            fail("not_prepared", keepBlocked = false)
            return
        }
        spec = next
        publish(VpnStatus(State.STARTING))
        saveUsage()
        network.start()
        val previous = tun
        try {
            val opened = if (next.tun) establish(next) else null
            tunnel?.close()
            tunnel = null
            tun = opened
            previous?.close()
            Core.prepare(this)
            tunnel = Bridge.open(next.core, (opened?.fd ?: -1).toLong(), Listener { worker.post(::refresh) })
            Recovery.arm(this)
            tunnel?.setInteractive(screenOn)
            if (network.current == null) tunnel?.setNetwork(false)
            scheduleTicks()
        } catch (e: Exception) {
            Log.w(TAG, "Could not start the session", e)
            tunnel = null
            fail(e.message ?: e.javaClass.simpleName, keepBlocked = next.killSwitch && tun != null)
        }
    }

    private fun establish(spec: SessionSpec): ParcelFileDescriptor {
        val builder = Builder()
            .setSession(getString(io.github.prizraknight.kitsune.R.string.app_name))
            .setMtu(spec.mtu)
            .addAddress("172.19.0.1", 30)
            .addRoute("0.0.0.0", 0)
            .addDnsServer("172.19.0.2")
            // Without IPv6 in the tunnel the route is still there and the core drops what comes, or it would leak.
            .addAddress("fdfe:dcba:9876::1", 126)
            .addRoute("::", 0)
            .setUnderlyingNetworks(network.current?.let { arrayOf(it) })
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) builder.setMetered(false)
        // The traffic of Kitsune itself must not enter the tunnel: it carries the tunnel.
        if (spec.onlySelected) {
            spec.packages.filter { it != packageName }.forEach { builder.allow(it) }
        } else {
            (spec.packages + packageName).distinct().forEach { builder.bypass(it) }
        }
        return builder.establish() ?: throw IllegalStateException("not_prepared")
    }

    private fun Builder.allow(name: String) = try {
        addAllowedApplication(name)
    } catch (_: PackageManager.NameNotFoundException) {
        this
    }

    private fun Builder.bypass(name: String) = try {
        addDisallowedApplication(name)
    } catch (_: PackageManager.NameNotFoundException) {
        this
    }

    /** Reports a failure. With [keepBlocked] the interface stays, so that nothing goes past the VPN. */
    private fun fail(error: String, keepBlocked: Boolean) {
        if (keepBlocked) {
            publish(VpnStatus(State.FAILED, error))
            return
        }
        release()
        publish(VpnStatus(State.OFF, error))
        leave()
    }

    private fun disconnect() {
        release()
        publish(VpnStatus(State.OFF))
        leave()
    }

    private fun leave() {
        Recovery.disarm(this)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun release() {
        worker.removeCallbacks(ticker)
        tunnel?.let {
            refresh()
            it.close()
        }
        saveUsage()
        tunnel = null
        network.stop()
        tun?.close()
        tun = null
    }

    private fun onNetworkChanged(network: Network?) {
        if (tun != null) setUnderlyingNetworks(network?.let { arrayOf(it) })
        tunnel?.setNetwork(network != null)
        refresh()
    }

    private fun scheduleTicks() {
        worker.removeCallbacks(ticker)
        if (tunnel != null) worker.post(ticker)
    }

    private fun refresh() {
        val core = JSONObject(tunnel?.status() ?: return)
        publish(VpnStatus(State.RUNNING, core = core))
        keepRecords()
    }

    /** Work of every tick that does not need its precision. */
    private fun keepRecords() {
        val elapsed = SystemClock.elapsedRealtime()
        if (elapsed - alarmPutOffAt > ALARM_PUT_OFF_MS) {
            alarmPutOffAt = elapsed
            Recovery.postpone(this, screenOn)
        }
        usage.add(status.active, status.downTotal - usageDown, status.upTotal - usageUp)
        usageDown = status.downTotal
        usageUp = status.upTotal
        val now = System.currentTimeMillis()
        if (now - usageSavedAt > USAGE_SAVE_MS) {
            usageSavedAt = now
            usage.flush()
        }
    }

    private fun saveUsage() {
        usage.flush()
        usageDown = 0
        usageUp = 0
    }

    private fun publish(next: VpnStatus) {
        val changed = next.state != status.state || next.phase != status.phase || next.active != status.active
        status = next
        latest = next
        if (next.isOn && (changed || screenOn)) notification.show(next, serverName(), spec?.showSpeed == true)
        if (changed) VpnTile.refresh(this)
        val iterator = clients.iterator()
        while (iterator.hasNext()) if (!send(iterator.next(), statusMessage())) iterator.remove()
    }

    private fun serverName(): String = spec?.names?.get(status.active) ?: spec?.names?.values?.firstOrNull().orEmpty()

    private fun onMessage(message: Message): Boolean {
        when (message.what) {
            MESSAGE_WATCH -> {
                clients += message.replyTo
                send(message.replyTo, statusMessage())
            }
            MESSAGE_UNWATCH -> clients.remove(message.replyTo)
            MESSAGE_SELECT -> try {
                tunnel?.select(message.data.getString(KEY_TEXT))
                refresh()
            } catch (e: Exception) {
                Log.w(TAG, "Could not switch the server", e)
            }
            MESSAGE_LOGS -> send(message.replyTo, textMessage(MESSAGE_LOGS, tunnel?.logs().orEmpty().takeLast(LOG_LIMIT)))
            else -> return false
        }
        return true
    }

    private fun statusMessage() = textMessage(MESSAGE_STATUS, status.toJson())

    private fun send(client: Messenger, message: Message): Boolean = try {
        client.send(message)
        true
    } catch (_: RemoteException) {
        false
    }

    companion object {
        const val ACTION_START = "io.github.prizraknight.kitsune.vpn.START"
        const val ACTION_STOP = "io.github.prizraknight.kitsune.vpn.STOP"
        const val ACTION_RECOVER = "io.github.prizraknight.kitsune.vpn.RECOVER"
        const val ACTION_BIND = "io.github.prizraknight.kitsune.vpn.BIND"

        const val MESSAGE_WATCH = 1
        const val MESSAGE_UNWATCH = 2
        const val MESSAGE_STATUS = 3
        const val MESSAGE_SELECT = 4
        const val MESSAGE_LOGS = 5
        const val KEY_TEXT = "text"

        private const val TAG = "KitsuneVpn"
        private const val TICK_MS = 1_000L
        private const val IDLE_TICK_MS = 30_000L
        private const val USAGE_SAVE_MS = 60_000L
        private const val ALARM_PUT_OFF_MS = 7_000L

        /** Binder transactions carry at most a megabyte, shared by all of them. */
        private const val LOG_LIMIT = 200_000

        /** The status for other components of the VPN process, such as the tile. */
        @Volatile
        var latest = VpnStatus(State.OFF)
            private set

        fun intent(context: Context, action: String): Intent =
            Intent(context, KitsuneVpnService::class.java).setAction(action)

        fun start(context: Context) {
            val intent = intent(context, ACTION_START)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            context.startService(intent(context, ACTION_STOP))
        }

        fun textMessage(what: Int, text: String): Message =
            Message.obtain(null, what).apply { data = Bundle().apply { putString(KEY_TEXT, text) } }
    }
}
