package io.github.prizraknight.kitsune.vpn

import android.content.Context
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * A session prepared by the app: the part for the core and the part for Android. It is stored
 * encrypted, so that the service can connect without the app, for example after a reboot.
 */
class SessionSpec private constructor(json: JSONObject) {
    private val android = json.getJSONObject("android")

    /** The session in the format of the core. */
    val core: String = json.getJSONObject("core").toString()
    val names: Map<String, String> = android.getJSONObject("names").let { names ->
        names.keys().asSequence().associateWith(names::getString)
    }
    val tun = android.optBoolean("tun", true)
    val mtu = android.optInt("mtu", 1500)
    val ipv6 = android.optBoolean("ipv6")
    val killSwitch = android.optBoolean("killSwitch", true)
    val startOnBoot = android.optBoolean("startOnBoot")
    val showSpeed = android.optBoolean("showSpeed", true)

    /** Packages that use the VPN alone, or that bypass it, depending on [onlySelected]. */
    val packages: List<String> = android.optJSONArray("packages").strings()
    val onlySelected = android.optBoolean("onlySelected")

    companion object {
        private const val NAME = "session"

        fun save(context: Context, json: String) = SecretStore(context).write(NAME, json)

        fun load(context: Context): SessionSpec? = try {
            SecretStore(context).read(NAME)?.let { SessionSpec(JSONObject(it)) }
        } catch (_: JSONException) {
            null
        }

        private fun JSONArray?.strings(): List<String> =
            if (this == null) emptyList() else List(length()) { getString(it) }
    }
}
