package io.github.prizraknight.kitsune

import android.app.ActivityManager
import android.app.Application
import android.os.Build
import android.os.Process
import io.github.prizraknight.kitsune.vpn.Recovery

/** Created in every process of the app: the one with the interface and the one with the VPN. */
class KitsuneApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        if (currentProcess()?.endsWith(":vpn") == true) Recovery.onProcessStart(this)
    }

    private fun currentProcess(): String? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
        getProcessName()
    } else {
        getSystemService(ActivityManager::class.java).runningAppProcesses
            ?.firstOrNull { it.pid == Process.myPid() }?.processName
    }
}
