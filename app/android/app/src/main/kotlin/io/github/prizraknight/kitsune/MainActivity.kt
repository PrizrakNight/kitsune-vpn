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

class MainActivity : FlutterActivity() {
    private var askedForNotifications = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Keeps server addresses and configs out of the recent-apps preview.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
    }

    override fun onDestroy() {
        if (isFinishing) TaskService.stop(this)
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "copySensitive" -> {
                        copySensitive(call.argument<String>("text").orEmpty())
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

    private companion object {
        const val CHANNEL = "io.github.prizraknight.kitsune/platform"
    }
}
