package io.github.prizraknight.kitsune.vpn

import android.content.Context
import android.content.pm.PackageManager
import io.github.prizraknight.kitsune.core.bridge.Bridge
import java.io.File

/** Prepares the native core for use in the current process. */
object Core {
    private var ready = false

    /** Loads the core and makes sure its routing data is on the disk. */
    @Synchronized
    fun prepare(context: Context) {
        if (ready) return
        Bridge.setup(installGeodata(context).path)
        ready = true
    }

    /** Runs a core operation that needs no session; see the documentation of `bridge.Invoke`. */
    fun invoke(context: Context, method: String, arguments: String): String {
        prepare(context)
        return Bridge.invoke(method, arguments)
    }

    /** The directory of geoip.dat and geosite.dat. */
    fun geodata(context: Context): File = File(context.filesDir, "geo")

    /**
     * Copies the bundled routing data after an install or an update of the app. The VPN process and
     * the app may do it at the same time, so every file is put in place with a rename.
     */
    private fun installGeodata(context: Context): File {
        val directory = geodata(context).apply { mkdirs() }
        val stamp = File(directory, "version")
        val version = packageUpdateTime(context)
        if (stamp.exists() && stamp.readText() == version) return directory
        for (name in listOf("geoip.dat", "geosite.dat")) {
            val temporary = File.createTempFile(name, null, directory)
            context.assets.open("geo/$name").use { input -> temporary.outputStream().use(input::copyTo) }
            temporary.renameTo(File(directory, name))
        }
        stamp.writeText(version)
        return directory
    }

    private fun packageUpdateTime(context: Context): String = try {
        context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime.toString()
    } catch (_: PackageManager.NameNotFoundException) {
        ""
    }
}
