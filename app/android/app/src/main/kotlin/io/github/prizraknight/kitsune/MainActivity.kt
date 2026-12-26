package io.github.prizraknight.kitsune

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.PersistableBundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.github.prizraknight.kitsune.vpn.VpnChannel

class MainActivity : FlutterActivity() {
    private var askedForNotifications = false
    private var vpn: VpnChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Keeps server addresses and configs out of the recent-apps preview.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (vpn?.onActivityResult(requestCode, resultCode, data) == true) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        vpn?.dispose()
        vpn = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        if (isFinishing) TaskService.stop(this)
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        vpn = VpnChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) handleIntent(intent)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "copySensitive" -> {
                        copySensitive(call.argument<String>("text").orEmpty())
                        result.success(null)
                    }
                    "requestNotifications" -> {
                        requestNotificationPermission()
                        result.success(null)
                    }
                    "showTask" -> {
                        requestNotificationPermission()
                        TaskService.show(
                            this,
                            call.argument<String>("title").orEmpty(),
                            call.argument<String>("text").orEmpty(),
                            call.argument<Int>("progress") ?: -1,
                        )
                        result.success(null)
                    }
                    "stopTask" -> {
                        TaskService.stop(this)
                        result.success(null)
                    }
                    "share" -> {
                        share(call.argument<String>("text").orEmpty())
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Hands over a share link, a shared text or an action of a notification or a shortcut. */
    private fun handleIntent(intent: Intent) {
        val text = when (intent.action) {
            Intent.ACTION_VIEW -> intent.dataString
            Intent.ACTION_SEND -> intent.getStringExtra(Intent.EXTRA_TEXT)
            OPEN_SERVERS -> OPEN_SERVERS
            CONNECT -> CONNECT
            else -> null
        }
        if (text != null) vpn?.onOpened(text)
    }

    /** Copies [text] marked as sensitive, so the system hides it in clipboard previews. */
    private fun copySensitive(text: String) {
        val clip = ClipData.newPlainText("Kitsune", text)
        clip.description.extras = PersistableBundle().apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
            } else {
                putBoolean("android.content.extra.IS_SENSITIVE", true)
            }
        }
        getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
    }

    /** Asks once for the notification permission that task progress needs on Android 13 and newer. */
    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val permission = android.Manifest.permission.POST_NOTIFICATIONS
        if (checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) return
        if (askedForNotifications) return
        askedForNotifications = true
        requestPermissions(arrayOf(permission), 0)
    }

    private fun share(text: String) {
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
        }
        startActivity(Intent.createChooser(send, null))
    }

    companion object {
        const val OPEN_SERVERS = "io.github.prizraknight.kitsune.SERVERS"
        const val CONNECT = "io.github.prizraknight.kitsune.CONNECT"
        private const val CHANNEL = "io.github.prizraknight.kitsune/platform"
    }
}
