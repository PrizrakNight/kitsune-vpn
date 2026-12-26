package io.github.prizraknight.kitsune.vpn

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.net.Uri
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import com.google.zxing.BinaryBitmap
import com.google.zxing.MultiFormatReader
import com.google.zxing.NotFoundException
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.integration.android.IntentIntegrator
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/** Gives the Flutter part of the app access to the VPN service, the core and related Android features. */
class VpnChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val context: Context = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val background = Executors.newCachedThreadPool()
    private val connection = VpnConnection(context) { events?.success(mapOf("status" to it)) }
    private val methods = MethodChannel(messenger, "$NAME/methods")
    private val eventChannel = EventChannel(messenger, "$NAME/events")

    private var events: EventChannel.EventSink? = null
    private var opened: String? = null
    private val waiting = mutableMapOf<Int, (resultCode: Int, data: Intent?) -> Unit>()

    init {
        methods.setMethodCallHandler(::onCall)
        eventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                events = sink
                connection.open()
                opened?.let { sink.success(mapOf("opened" to it)) }
                opened = null
            }

            override fun onCancel(arguments: Any?) {
                events = null
                connection.close()
            }
        })
    }

    fun dispose() {
        methods.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        connection.close()
        background.shutdown()
    }

    /** Passes a link, a shared text or an action the app was opened with to Flutter. */
    fun onOpened(text: String) {
        val sink = events
        if (sink == null) opened = text else sink.success(mapOf("opened" to text))
    }

    /** Returns whether the result belonged to a request of this class. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        val handler = waiting.remove(requestCode) ?: return false
        handler(resultCode, data)
        return true
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "invoke" -> inBackground(result) { Core.invoke(context, call.text("method"), call.text("arguments")) }
            "readSecret" -> inBackground(result) { SecretStore(context).read(call.text("name")) }
            "writeSecret" -> inBackground(result) { SecretStore(context).write(call.text("name"), call.text("text")) }
            "saveSession" -> inBackground(result) { SessionSpec.save(context, call.text("session")) }
            "prepare" -> prepare(result)
            "start" -> result.complete { KitsuneVpnService.start(context) }
            "stop" -> result.complete { KitsuneVpnService.stop(context) }
            "select" -> result.complete { connection.select(call.text("id")) }
            "logs" -> connection.logs(result::success)
            "usage" -> inBackground(result) { UsageStore(context).read() }
            "clearUsage" -> inBackground(result) { UsageStore(context).clear() }
            "apps" -> inBackground(result, ::apps)
            "appIcon" -> inBackground(result) { icon(call.text("package")) }
            "scan" -> scan(result)
            "readImage" -> pick("image/*", result) { decodeQr(it) }
            "readFile" -> pick("*/*", result) { uri ->
                context.contentResolver.openInputStream(uri)?.use { it.readBytes().toString(Charsets.UTF_8) }
            }
            "saveFile" -> saveFile(call.text("name"), call.text("text"), result)
            "geodata" -> inBackground(result) {
                Core.prepare(context)
                Core.geodata(context).path
            }
            "openVpnSettings" -> result.complete { open(Intent(Settings.ACTION_VPN_SETTINGS)) }
            "isBatteryUnrestricted" -> result.success(
                context.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(context.packageName),
            )
            "openBatterySettings" -> result.complete { open(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) }
            else -> result.notImplemented()
        }
    }

    /** Asks for the permission to run a VPN; the result tells whether the user agreed. */
    private fun prepare(result: MethodChannel.Result) {
        val request = VpnService.prepare(activity)
        if (request == null) {
            result.success(true)
        } else {
            launch(REQUEST_VPN, request, result) { code, _ -> result.success(code == Activity.RESULT_OK) }
        }
    }

    private fun scan(result: MethodChannel.Result) {
        val request = IntentIntegrator(activity)
            .setDesiredBarcodeFormats(IntentIntegrator.QR_CODE)
            .setBeepEnabled(false)
            .setOrientationLocked(false)
            .setPrompt("")
            .createScanIntent()
        launch(REQUEST_SCAN, request, result) { code, data ->
            result.success(IntentIntegrator.parseActivityResult(code, data)?.contents)
        }
    }

    private fun pick(type: String, result: MethodChannel.Result, read: (Uri) -> String?) {
        val request = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(type)
        launch(REQUEST_PICK, request, result) { code, data ->
            val uri = data?.data
            if (code != Activity.RESULT_OK || uri == null) result.success(null) else inBackground(result) { read(uri) }
        }
    }

    private fun saveFile(name: String, text: String, result: MethodChannel.Result) {
        val request = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/octet-stream")
            .putExtra(Intent.EXTRA_TITLE, name)
        launch(REQUEST_SAVE, request, result) { code, data ->
            val uri = data?.data
            if (code != Activity.RESULT_OK || uri == null) {
                result.success(false)
            } else {
                inBackground(result) {
                    context.contentResolver.openOutputStream(uri, "wt")?.use { it.write(text.toByteArray()) } != null
                }
            }
        }
    }

    private fun launch(code: Int, intent: Intent, result: MethodChannel.Result, onResult: (Int, Intent?) -> Unit) {
        // A request that Android dropped must not leave its caller waiting forever.
        waiting.remove(code)?.invoke(Activity.RESULT_CANCELED, null)
        waiting[code] = onResult
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, code)
        } catch (e: ActivityNotFoundException) {
            waiting.remove(code)
            result.error("unavailable", e.message, null)
        }
    }

    private fun open(intent: Intent) = try {
        activity.startActivity(intent)
    } catch (_: ActivityNotFoundException) {
        activity.startActivity(Intent(Settings.ACTION_SETTINGS))
    }

    /** Lists the apps that can use the network. */
    private fun apps(): List<Map<String, Any>> {
        val manager = context.packageManager
        val flags = PackageManager.GET_PERMISSIONS
        val packages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            manager.getInstalledPackages(PackageManager.PackageInfoFlags.of(flags.toLong()))
        } else {
            manager.getInstalledPackages(flags)
        }
        return packages.mapNotNull { info ->
            val app = info.applicationInfo ?: return@mapNotNull null
            val online = info.requestedPermissions?.contains(android.Manifest.permission.INTERNET) == true
            if (!online || info.packageName == context.packageName) return@mapNotNull null
            mapOf(
                "package" to info.packageName,
                "name" to manager.getApplicationLabel(app).toString(),
                "system" to (app.flags and ApplicationInfo.FLAG_SYSTEM != 0),
            )
        }
    }

    private fun icon(name: String): ByteArray? = try {
        val drawable = context.packageManager.getApplicationIcon(name)
        val bitmap = Bitmap.createBitmap(ICON_SIZE, ICON_SIZE, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, ICON_SIZE, ICON_SIZE)
        drawable.draw(Canvas(bitmap))
        ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    private fun decodeQr(uri: Uri): String? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        val scale = maxOf(bounds.outWidth, bounds.outHeight) / QR_IMAGE_SIZE
        val options = BitmapFactory.Options().apply { inSampleSize = maxOf(scale, 1) }
        val bitmap = context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
            ?: return null
        val pixels = IntArray(bitmap.width * bitmap.height)
        bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
        val source = RGBLuminanceSource(bitmap.width, bitmap.height, pixels)
        return try {
            MultiFormatReader().decode(BinaryBitmap(HybridBinarizer(source))).text
        } catch (_: NotFoundException) {
            null
        }
    }

    private fun <T> inBackground(result: MethodChannel.Result, work: () -> T) {
        background.execute {
            val outcome = runCatching(work)
            main.post { result.finish(outcome) }
        }
    }

    private fun MethodChannel.Result.complete(work: () -> Unit) = finish(runCatching(work))

    private fun MethodChannel.Result.finish(outcome: Result<Any?>) = outcome.fold(
        { success(it.takeUnless { value -> value is Unit }) },
        { error("failed", it.message ?: it.javaClass.simpleName, null) },
    )

    private fun MethodCall.text(name: String): String = argument<String>(name).orEmpty()

    private companion object {
        const val NAME = "io.github.prizraknight.kitsune/vpn"
        const val REQUEST_VPN = 101
        const val REQUEST_SCAN = 102
        const val REQUEST_PICK = 103
        const val REQUEST_SAVE = 104
        const val ICON_SIZE = 96
        const val QR_IMAGE_SIZE = 1600
    }
}
