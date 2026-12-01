package com.hero5remote.hero5_remote

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

@OptIn(UnstableApi::class)
class MainActivity : FlutterActivity() {

    companion object {
        private const val METHOD_CHANNEL = "com.hero5remote/native"
        private const val EVENT_CHANNEL = "com.hero5remote/events"
        private const val REQ_PERMISSIONS = 4099
    }

    private lateinit var bleManager: GoProBleManager
    private lateinit var wifiManager: GoProWifiManager
    private lateinit var previewPlayer: GoProPreviewPlayer
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bleManager = GoProBleManager(applicationContext)
        wifiManager = GoProWifiManager(applicationContext)
        previewPlayer = GoProPreviewPlayer(applicationContext, flutterEngine.renderer)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    NativeEventBus.attach(events)
                }

                override fun onCancel(arguments: Any?) {
                    NativeEventBus.attach(null)
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result -> handleMethodCall(call, result) }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestPermissions" -> requestRequiredPermissions(result)

            "startBleScan" -> {
                val started = bleManager.startScan()
                result.success(started)
            }

            "stopBleScan" -> {
                bleManager.stopScan()
                result.success(true)
            }

            "wakeAndReadWifiCredentials" -> {
                val address = call.argument<String>("address")
                if (address.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing BLE address", null)
                    return
                }
                bleManager.wakeAndReadWifiCredentials(
                    address = address,
                    onResult = { creds -> runOnUiThread { result.success(creds) } },
                    onError = { err -> runOnUiThread { result.error("BLE_ERROR", err, null) } }
                )
            }

            "connectToWifiAp" -> {
                val ssid = call.argument<String>("ssid") ?: ""
                val password = call.argument<String>("password") ?: ""
                if (ssid.isBlank()) {
                    result.error("INVALID_ARGS", "Missing Wi-Fi SSID", null)
                    return
                }
                wifiManager.connectToWifiAp(
                    ssid = ssid,
                    password = password,
                    onConnected = { result.success(true) },
                    onError = { err -> result.error("WIFI_ERROR", err, null) }
                )
            }

            "bindExistingWifi" -> {
                val bound = wifiManager.bindExistingWifiNetwork()
                result.success(bound)
            }

            "unbindWifi" -> {
                previewPlayer.stop(sendCameraStop = false)
                wifiManager.unbindNetwork()
                bleManager.disconnectGatt()
                result.success(true)
            }

            "startLivePreview" -> {
                previewPlayer.start(
                    onStarted = { textureId -> result.success(textureId) },
                    onError = { err -> result.error("PREVIEW_ERROR", err, null) }
                )
            }

            "stopLivePreview" -> {
                val sendStop = call.argument<Boolean>("sendCameraStop") ?: true
                previewPlayer.stop(sendCameraStop = sendStop)
                result.success(true)
            }

            "getPreviewDiagnostics" -> {
                result.success(PreviewDiagnostics.snapshot())
            }

            "enqueueDownload" -> {
                val id = call.argument<String>("id") ?: ""
                val url = call.argument<String>("url") ?: ""
                val filename = call.argument<String>("filename") ?: "GOPRO.MP4"
                val isVideo = call.argument<Boolean>("isVideo") ?: false
                val isDemo = call.argument<Boolean>("isDemo") ?: false

                val intent = Intent(applicationContext, Hero5ForegroundService::class.java).apply {
                    action = Hero5ForegroundService.ACTION_ENQUEUE_DOWNLOAD
                    putExtra(Hero5ForegroundService.EXTRA_ID, id)
                    putExtra(Hero5ForegroundService.EXTRA_URL, url)
                    putExtra(Hero5ForegroundService.EXTRA_FILENAME, filename)
                    putExtra(Hero5ForegroundService.EXTRA_IS_VIDEO, isVideo)
                    putExtra(Hero5ForegroundService.EXTRA_IS_DEMO, isDemo)
                }
                try {
                    applicationContext.startForegroundService(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("FGS_ERROR", "Could not start download service: ${e.message}", null)
                }
            }

            "cancelDownloads" -> {
                val intent = Intent(applicationContext, Hero5ForegroundService::class.java).apply {
                    action = Hero5ForegroundService.ACTION_CANCEL_DOWNLOADS
                }
                try {
                    applicationContext.startService(intent)
                } catch (_: Exception) {
                }
                result.success(true)
            }

            "startCountdown" -> {
                val delaySeconds = call.argument<Int>("delaySeconds") ?: 5
                val muteCues = call.argument<Boolean>("muteCues") ?: false
                val cameraWarningBeep = call.argument<Boolean>("cameraWarningBeep") ?: false
                val isDemo = call.argument<Boolean>("isDemo") ?: false
                val modeLabel = call.argument<String>("modeLabel") ?: "Capture"

                val intent = Intent(applicationContext, Hero5ForegroundService::class.java).apply {
                    action = Hero5ForegroundService.ACTION_START_COUNTDOWN
                    putExtra(Hero5ForegroundService.EXTRA_DELAY_SECONDS, delaySeconds)
                    putExtra(Hero5ForegroundService.EXTRA_MUTE_CUES, muteCues)
                    putExtra(Hero5ForegroundService.EXTRA_CAMERA_WARNING_BEEP, cameraWarningBeep)
                    putExtra(Hero5ForegroundService.EXTRA_IS_DEMO, isDemo)
                    putExtra(Hero5ForegroundService.EXTRA_MODE_LABEL, modeLabel)
                }
                try {
                    applicationContext.startForegroundService(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("FGS_ERROR", "Could not start countdown service: ${e.message}", null)
                }
            }

            "cancelCountdown" -> {
                val intent = Intent(applicationContext, Hero5ForegroundService::class.java).apply {
                    action = Hero5ForegroundService.ACTION_CANCEL_COUNTDOWN
                }
                try {
                    applicationContext.startService(intent)
                } catch (_: Exception) {
                }
                result.success(true)
            }

            else -> result.notImplemented()
        }
    }

    private fun requestRequiredPermissions(result: MethodChannel.Result) {
        val needed = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            needed.add(Manifest.permission.BLUETOOTH_SCAN)
            needed.add(Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            needed.add(Manifest.permission.ACCESS_FINE_LOCATION)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            needed.add(Manifest.permission.POST_NOTIFICATIONS)
        }

        val missing = needed.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isEmpty()) {
            result.success(true)
            return
        }
        pendingPermissionResult = result
        requestPermissions(missing.toTypedArray(), REQ_PERMISSIONS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_PERMISSIONS) {
            val granted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    override fun onDestroy() {
        previewPlayer.dispose()
        bleManager.stopScan()
        bleManager.disconnectGatt()
        super.onDestroy()
    }
}
