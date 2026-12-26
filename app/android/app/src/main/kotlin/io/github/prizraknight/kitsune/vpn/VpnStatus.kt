package io.github.prizraknight.kitsune.vpn

import org.json.JSONObject

/** State of the service together with the latest status reported by the core. */
class VpnStatus(val state: State, val error: String? = null, private val core: JSONObject? = null) {
    enum class State { OFF, STARTING, RUNNING, FAILED }

    val phase: String get() = core?.optString("phase").orEmpty()
    val active: String get() = core?.optString("active").orEmpty()
    val since: Long get() = core?.optLong("since") ?: 0
    val down: Long get() = core?.optLong("down") ?: 0
    val up: Long get() = core?.optLong("up") ?: 0
    val downTotal: Long get() = core?.optLong("downTotal") ?: 0
    val upTotal: Long get() = core?.optLong("upTotal") ?: 0
    val isOn: Boolean get() = state != State.OFF
    val isProtected: Boolean get() = state == State.RUNNING && phase == "connected"

    fun toJson(): String = JSONObject()
        .put("state", state.name.lowercase())
        .put("error", error)
        .put("core", core)
        .toString()
}
