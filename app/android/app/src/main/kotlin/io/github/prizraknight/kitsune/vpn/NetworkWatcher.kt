package io.github.prizraknight.kitsune.vpn

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.Handler

/**
 * Follows the network under the VPN. [onChange] receives the new network, or `null` when there is none.
 * It is not called for the network that was there when the watching began, except through [current].
 */
class NetworkWatcher(context: Context, private val handler: Handler, private val onChange: (Network?) -> Unit) {
    private val manager = context.getSystemService(ConnectivityManager::class.java)
    private var started = false

    var current: Network? = null
        private set

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) = switchTo(network)

        override fun onLost(network: Network) {
            if (network == current) switchTo(null)
        }
    }

    fun start() {
        if (started) return
        started = true
        current = manager.activeNetwork?.takeIf(::isUnderlying)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val request = NetworkRequest.Builder()
                .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                .build()
            manager.registerBestMatchingNetworkCallback(request, callback, handler)
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.registerDefaultNetworkCallback(callback, handler)
        } else {
            manager.registerDefaultNetworkCallback(callback)
        }
    }

    fun stop() {
        if (!started) return
        started = false
        manager.unregisterNetworkCallback(callback)
        current = null
    }

    private fun switchTo(network: Network?) {
        handler.post {
            if (!started || network == current || network != null && !isUnderlying(network)) return@post
            current = network
            onChange(network)
        }
    }

    private fun isUnderlying(network: Network): Boolean =
        manager.getNetworkCapabilities(network)?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == false
}
