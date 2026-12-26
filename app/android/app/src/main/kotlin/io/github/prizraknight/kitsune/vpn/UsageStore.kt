package io.github.prizraknight.kitsune.vpn

import android.content.Context
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Traffic per day and per server. The file is written by the VPN process and read by the app:
 * `{"2026-01-31": {"server id": [down, up]}}`.
 */
class UsageStore(context: Context) {
    private val file = AtomicFile(File(context.filesDir, "usage.json"))
    private var days: JSONObject? = null

    fun read(): String = try {
        file.readFully().toString(Charsets.UTF_8)
    } catch (_: IOException) {
        "{}"
    }

    fun clear() = file.delete()

    /** Adds bytes to the counters of today. */
    fun add(server: String, down: Long, up: Long) {
        if (down <= 0 && up <= 0) return
        val days = days ?: load().also { days = it }
        val key = SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(Date())
        val day = days.optJSONObject(key) ?: JSONObject().also { days.put(key, it) }
        val old = day.optJSONArray(server)
        day.put(server, JSONArray(listOf((old?.optLong(0) ?: 0) + down, (old?.optLong(1) ?: 0) + up)))
    }

    /** Writes the counters to the disk, forgetting days older than [DAYS_KEPT]. */
    fun flush() {
        val days = days ?: return
        days.keys().asSequence().toList().sorted().dropLast(DAYS_KEPT).forEach(days::remove)
        val stream = file.startWrite()
        try {
            stream.write(days.toString().toByteArray())
            file.finishWrite(stream)
        } catch (_: IOException) {
            file.failWrite(stream)
        }
    }

    private fun load(): JSONObject = try {
        JSONObject(read())
    } catch (_: JSONException) {
        JSONObject()
    }

    private companion object {
        const val DAYS_KEPT = 90
    }
}
