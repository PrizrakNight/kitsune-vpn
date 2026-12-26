package io.github.prizraknight.kitsune.vpn

import android.content.ComponentName
import android.content.Context
import android.content.ServiceConnection
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.RemoteException

/** Talks to [KitsuneVpnService] from the app. All methods and callbacks belong to the main thread. */
class VpnConnection(private val context: Context, private val onStatus: (String) -> Unit) {
    private val replies = Messenger(Handler(Looper.getMainLooper(), ::onReply))
    private val pendingLogs = mutableListOf<(String) -> Unit>()
    private var service: Messenger? = null
    private var bound = false

    private val connection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName, binder: IBinder) {
            service = Messenger(binder)
            send(KitsuneVpnService.MESSAGE_WATCH)
        }

        // Android restarts the process and connects again on its own.
        override fun onServiceDisconnected(name: ComponentName) {
            service = null
            onStatus(VpnStatus(VpnStatus.State.OFF).toJson())
        }
    }

    fun open() {
        if (bound) return
        val intent = KitsuneVpnService.intent(context, KitsuneVpnService.ACTION_BIND)
        bound = context.bindService(intent, connection, Context.BIND_AUTO_CREATE)
    }

    fun close() {
        if (!bound) return
        send(KitsuneVpnService.MESSAGE_UNWATCH)
        context.unbindService(connection)
        bound = false
        service = null
    }

    fun select(server: String) = send(KitsuneVpnService.MESSAGE_SELECT, server)

    /** Asks for the recent log lines of the session; [onLogs] gets an empty text when there is none. */
    fun logs(onLogs: (String) -> Unit) {
        if (service == null) onLogs("") else {
            pendingLogs += onLogs
            send(KitsuneVpnService.MESSAGE_LOGS)
        }
    }

    private fun send(what: Int, text: String = "") {
        val message = KitsuneVpnService.textMessage(what, text).apply { replyTo = replies }
        try {
            service?.send(message)
        } catch (_: RemoteException) {
            service = null
        }
    }

    private fun onReply(message: Message): Boolean {
        val text = message.data.getString(KitsuneVpnService.KEY_TEXT).orEmpty()
        when (message.what) {
            KitsuneVpnService.MESSAGE_STATUS -> onStatus(text)
            KitsuneVpnService.MESSAGE_LOGS -> {
                pendingLogs.forEach { it(text) }
                pendingLogs.clear()
            }
            else -> return false
        }
        return true
    }
}
