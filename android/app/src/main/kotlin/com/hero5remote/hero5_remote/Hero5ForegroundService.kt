package com.hero5remote.hero5_remote

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.MediaStore
import java.io.BufferedInputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Android Foreground Service managing two background-safe operations:
 * 1. Streaming GoPro media downloads directly into MediaStore (DCIM/GoPro album)
 * 2. Multi-minute Delayed Start countdown with live notification, Hero 5 keep-alive pings,
 *    optional 3-2-1 audio/haptic cues, and shutter firing at 0.
 */
class Hero5ForegroundService : Service() {

    companion object {
        private const val CHANNEL_ID = "hero5_remote_active"
        private const val ALERT_CHANNEL_ID = "hero5_remote_alerts"
        private const val NOTIF_ID = 5001
        private const val ALERT_NOTIF_ID = 5002

        const val ACTION_ENQUEUE_DOWNLOAD = "com.hero5remote.action.ENQUEUE_DOWNLOAD"
        const val ACTION_CANCEL_DOWNLOADS = "com.hero5remote.action.CANCEL_DOWNLOADS"
        const val ACTION_START_COUNTDOWN = "com.hero5remote.action.START_COUNTDOWN"
        const val ACTION_CANCEL_COUNTDOWN = "com.hero5remote.action.CANCEL_COUNTDOWN"

        const val EXTRA_ID = "id"
        const val EXTRA_URL = "url"
        const val EXTRA_FILENAME = "filename"
        const val EXTRA_IS_VIDEO = "isVideo"
        const val EXTRA_IS_DEMO = "isDemo"

        const val EXTRA_DELAY_SECONDS = "delaySeconds"
        const val EXTRA_MUTE_CUES = "muteCues"
        const val EXTRA_CAMERA_WARNING_BEEP = "cameraWarningBeep"
        const val EXTRA_MODE_LABEL = "modeLabel"
    }

    private data class DownloadJob(
        val id: String,
        val url: String,
        val filename: String,
        val isVideo: Boolean,
        val isDemo: Boolean
    )

    private val downloadQueue = ConcurrentLinkedQueue<DownloadJob>()
    private val downloadExecutor = Executors.newSingleThreadExecutor()
    private val locateExecutor = Executors.newSingleThreadExecutor()
    private val scheduler: ScheduledExecutorService = Executors.newSingleThreadScheduledExecutor()

    private val isDownloading = AtomicBoolean(false)
    private val cancelDownloadsFlag = AtomicBoolean(false)

    @Volatile
    private var countdownFuture: ScheduledFuture<*>? = null
    @Volatile
    private var countdownRemaining = 0
    @Volatile
    private var countdownDemo = false
    @Volatile
    private var countdownMute = false
    @Volatile
    private var countdownCameraBeep = false
    @Volatile
    private var cameraLocateActive = false
    @Volatile
    private var countdownLabel = "Capture"

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannels()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_ENQUEUE_DOWNLOAD -> {
                val id = intent.getStringExtra(EXTRA_ID)
                if (id.isNullOrEmpty()) {
                    stopIfIdle()
                    return START_NOT_STICKY
                }
                val job = DownloadJob(
                    id = id,
                    url = intent.getStringExtra(EXTRA_URL) ?: "",
                    filename = intent.getStringExtra(EXTRA_FILENAME) ?: "GOPRO_MEDIA",
                    isVideo = intent.getBooleanExtra(EXTRA_IS_VIDEO, false),
                    isDemo = intent.getBooleanExtra(EXTRA_IS_DEMO, false)
                )
                // Always promote to foreground FIRST before doing any work or checks
                promoteToForeground("Saving ${job.filename}…", includeCancelDownloads = true)
                cancelDownloadsFlag.set(false)
                downloadQueue.add(job)
                drainDownloadQueue()
            }

            ACTION_CANCEL_DOWNLOADS -> {
                cancelDownloadsFlag.set(true)
                downloadQueue.clear()
                NativeEventBus.emit("download_cancelled")
                stopIfIdle()
            }

            ACTION_START_COUNTDOWN -> {
                val totalSeconds = intent.getIntExtra(EXTRA_DELAY_SECONDS, 5).coerceAtLeast(1)
                val mute = intent.getBooleanExtra(EXTRA_MUTE_CUES, false)
                val cameraBeep = intent.getBooleanExtra(EXTRA_CAMERA_WARNING_BEEP, false)
                val demo = intent.getBooleanExtra(EXTRA_IS_DEMO, false)
                val label = intent.getStringExtra(EXTRA_MODE_LABEL) ?: "Capture"
                // Always promote to foreground FIRST before clearing/starting timers
                promoteToForeground(
                    "Starting $label in ${formatCountdown(totalSeconds)}",
                    includeCancelCountdown = true
                )
                startCountdown(totalSeconds, mute, cameraBeep, demo, label)
            }

            ACTION_CANCEL_COUNTDOWN -> {
                cancelCountdown(emitEvent = true)
            }

            else -> {
                stopIfIdle()
            }
        }
        return START_NOT_STICKY
    }

    private fun createNotificationChannels() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val activeChannel = NotificationChannel(
            CHANNEL_ID,
            "Active Camera Tasks",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Shows progress for GoPro media downloads and delayed start countdowns."
        }
        val alertChannel = NotificationChannel(
            ALERT_CHANNEL_ID,
            "Camera Alerts",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Alerts if a delayed capture fails or camera disconnects."
        }
        nm.createNotificationChannel(activeChannel)
        nm.createNotificationChannel(alertChannel)
    }

    private fun promoteToForeground(
        text: String,
        progress: Int? = null,
        includeCancelCountdown: Boolean = false,
        includeCancelDownloads: Boolean = false
    ) {
        try {
            val notification = buildNotification(
                text = text,
                progress = progress,
                includeCancelCountdown = includeCancelCountdown,
                includeCancelDownloads = includeCancelDownloads
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIF_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                )
            } else {
                startForeground(NOTIF_ID, notification)
            }
        } catch (e: Exception) {
            NativeEventBus.emit(
                "countdown_error",
                mapOf("message" to "Foreground notification error: ${e.message}")
            )
        }
    }

    private fun updateNotification(
        text: String,
        progress: Int? = null,
        includeCancelCountdown: Boolean = false,
        includeCancelDownloads: Boolean = false
    ) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(
                NOTIF_ID,
                buildNotification(
                    text = text,
                    progress = progress,
                    includeCancelCountdown = includeCancelCountdown,
                    includeCancelDownloads = includeCancelDownloads
                )
            )
        } catch (_: Exception) {
        }
    }

    private fun buildNotification(
        text: String,
        progress: Int?,
        includeCancelCountdown: Boolean,
        includeCancelDownloads: Boolean
    ): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPending = PendingIntent.getActivity(
            this,
            0,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val smallIcon = if (includeCancelCountdown) {
            android.R.drawable.ic_lock_idle_alarm
        } else {
            android.R.drawable.stat_sys_download
        }

        val builder = Notification.Builder(this, CHANNEL_ID)
            .setContentTitle("Hero5 Remote")
            .setContentText(text)
            .setSmallIcon(smallIcon)
            .setContentIntent(openPending)
            .setOngoing(true)
            .setOnlyAlertOnce(true)

        if (progress != null) {
            builder.setProgress(100, progress.coerceIn(0, 100), false)
        }

        val cancelIcon = Icon.createWithResource(this, android.R.drawable.ic_menu_close_clear_cancel)

        if (includeCancelCountdown) {
            val cancelIntent = Intent(this, Hero5ForegroundService::class.java).apply {
                action = ACTION_CANCEL_COUNTDOWN
            }
            val cancelPending = PendingIntent.getService(
                this,
                101,
                cancelIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val action = Notification.Action.Builder(
                cancelIcon,
                "Cancel Countdown",
                cancelPending
            ).build()
            builder.addAction(action)
        } else if (includeCancelDownloads) {
            val cancelIntent = Intent(this, Hero5ForegroundService::class.java).apply {
                action = ACTION_CANCEL_DOWNLOADS
            }
            val cancelPending = PendingIntent.getService(
                this,
                102,
                cancelIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val action = Notification.Action.Builder(
                cancelIcon,
                "Cancel",
                cancelPending
            ).build()
            builder.addAction(action)
        }

        return builder.build()
    }

    private fun postAlertNotification(title: String, body: String) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val notif = Notification.Builder(this, ALERT_CHANNEL_ID)
                .setContentTitle(title)
                .setContentText(body)
                .setSmallIcon(android.R.drawable.stat_notify_error)
                .setAutoCancel(true)
                .build()
            nm.notify(ALERT_NOTIF_ID, notif)
        } catch (_: Exception) {
        }
    }

    // ==================== MEDIA DOWNLOAD QUEUE ====================

    private fun drainDownloadQueue() {
        if (!isDownloading.compareAndSet(false, true)) return
        downloadExecutor.execute {
            try {
                while (true) {
                    if (cancelDownloadsFlag.get()) break
                    val job = downloadQueue.poll() ?: break
                    runDownloadJob(job)
                }
            } finally {
                isDownloading.set(false)
                stopIfIdle()
            }
        }
    }

    private fun runDownloadJob(job: DownloadJob) {
        if (job.isDemo) {
            for (pct in listOf(15, 38, 64, 88, 100)) {
                if (cancelDownloadsFlag.get()) return
                updateNotification(
                    "Saving ${job.filename} ($pct%) — Demo",
                    progress = pct,
                    includeCancelDownloads = true
                )
                NativeEventBus.emit(
                    "download_progress",
                    mapOf("id" to job.id, "progress" to pct)
                )
                Thread.sleep(320)
            }
            NativeEventBus.emit("download_complete", mapOf("id" to job.id))
            return
        }

        val mimeType = if (job.isVideo) "video/mp4" else "image/jpeg"
        val collection = if (job.isVideo) {
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        } else {
            MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        }

        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, job.filename)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
            put(MediaStore.MediaColumns.RELATIVE_PATH, "DCIM/GoPro")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }

        val itemUri = contentResolver.insert(collection, values)
        if (itemUri == null) {
            NativeEventBus.emit(
                "download_error",
                mapOf("id" to job.id, "message" to "Could not create MediaStore entry for ${job.filename}")
            )
            return
        }

        var conn: HttpURLConnection? = null
        try {
            conn = (URL(job.url).openConnection() as HttpURLConnection).apply {
                connectTimeout = 15000
                readTimeout = 25000
                requestMethod = "GET"
            }
            val code = conn.responseCode
            if (code !in 200..299) {
                throw IllegalStateException("HTTP $code from GoPro for ${job.filename}")
            }
            val totalBytes = conn.contentLengthLong
            var copiedBytes = 0L
            var lastReportedPct = -1

            BufferedInputStream(conn.inputStream).use { input ->
                contentResolver.openOutputStream(itemUri)?.use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        if (cancelDownloadsFlag.get()) {
                            contentResolver.delete(itemUri, null, null)
                            return
                        }
                        val read = input.read(buffer)
                        if (read == -1) break
                        output.write(buffer, 0, read)
                        copiedBytes += read

                        val pct = if (totalBytes > 0) {
                            ((copiedBytes * 100) / totalBytes).toInt().coerceIn(0, 99)
                        } else {
                            50
                        }
                        if (pct != lastReportedPct && (pct - lastReportedPct >= 3 || pct == 0)) {
                            lastReportedPct = pct
                            updateNotification(
                                "Saving ${job.filename} ($pct%)",
                                progress = pct,
                                includeCancelDownloads = true
                            )
                            NativeEventBus.emit(
                                "download_progress",
                                mapOf("id" to job.id, "progress" to pct)
                            )
                        }
                    }
                    output.flush()
                } ?: throw IllegalStateException("Could not open MediaStore output stream.")
            }

            val publishValues = ContentValues().apply {
                put(MediaStore.MediaColumns.IS_PENDING, 0)
            }
            contentResolver.update(itemUri, publishValues, null, null)

            NativeEventBus.emit(
                "download_progress",
                mapOf("id" to job.id, "progress" to 100)
            )
            NativeEventBus.emit("download_complete", mapOf("id" to job.id))
        } catch (e: Exception) {
            try {
                contentResolver.delete(itemUri, null, null)
            } catch (_: Exception) {
            }
            NativeEventBus.emit(
                "download_error",
                mapOf("id" to job.id, "message" to (e.message ?: "Download failed"))
            )
        } finally {
            conn?.disconnect()
        }
    }

    // ==================== DELAYED START COUNTDOWN ====================

    private fun clearCountdownTimerOnly() {
        countdownFuture?.cancel(false)
        countdownFuture = null
        countdownRemaining = 0
        if (cameraLocateActive) {
            cameraLocateActive = false
            if (!countdownDemo) {
                dispatchHero5Locate(false)
            }
        }
        releaseWakeLock()
    }

    private fun startCountdown(
        totalSeconds: Int,
        muteCues: Boolean,
        cameraWarningBeep: Boolean,
        isDemo: Boolean,
        modeLabel: String
    ) {
        // Clear any prior timer WITHOUT calling stopIfIdle()/stopSelf()!
        clearCountdownTimerOnly()
        acquireWakeLock(totalSeconds)

        countdownRemaining = totalSeconds
        countdownMute = muteCues
        // Skip camera Locate warning if delay is under 3s (needs T-2s..T-1s window + 1s silent gap)
        countdownCameraBeep = cameraWarningBeep && totalSeconds >= 3
        cameraLocateActive = false
        countdownDemo = isDemo
        countdownLabel = modeLabel

        NativeEventBus.emit("countdown_tick", mapOf("remainingSeconds" to totalSeconds))

        var ticksElapsed = 0
        countdownFuture = scheduler.scheduleAtFixedRate({
            try {
                countdownRemaining -= 1
                ticksElapsed += 1

                if (countdownRemaining > 0) {
                    updateNotification(
                        "Starting $countdownLabel in ${formatCountdown(countdownRemaining)}",
                        includeCancelCountdown = true
                    )
                    NativeEventBus.emit(
                        "countdown_tick",
                        mapOf("remainingSeconds" to countdownRemaining)
                    )

                    if (!countdownMute && countdownRemaining <= 3) {
                        playCountdownCue(finalTrigger = false)
                    }

                    // Optional HERO5 camera Locate pulse: ON at T-2s, OFF at T-1s (clean 1s silent gap before shutter)
                    if (countdownCameraBeep && !countdownDemo) {
                        if (countdownRemaining == 2 && !cameraLocateActive) {
                            cameraLocateActive = true
                            dispatchHero5Locate(true)
                        } else if (countdownRemaining == 1 && cameraLocateActive) {
                            cameraLocateActive = false
                            dispatchHero5Locate(false)
                        }
                    }

                    // Keep Hero 5 Black awake & verify Wi-Fi connectivity every 10s
                    if (!countdownDemo && ticksElapsed % 10 == 0) {
                        if (!pingHero5Status()) {
                            abortCountdownWithError("Lost connection to HERO5 Black during countdown. Delayed capture aborted.")
                        }
                    }
                } else {
                    // Time reached 0: fire shutter!
                    clearCountdownTimerOnly()

                    if (!countdownMute) {
                        playCountdownCue(finalTrigger = true)
                    }

                    if (countdownDemo) {
                        NativeEventBus.emit("countdown_fired", mapOf("demo" to true))
                    } else {
                        val ok = triggerHero5Shutter()
                        if (ok) {
                            NativeEventBus.emit("countdown_fired", mapOf("demo" to false))
                        } else {
                            abortCountdownWithError("HERO5 Black disconnected before capture could start.")
                            return@scheduleAtFixedRate
                        }
                    }
                    stopIfIdle()
                }
            } catch (e: Exception) {
                abortCountdownWithError("Countdown error: ${e.message}")
            }
        }, 1, 1, TimeUnit.SECONDS)
    }

    private fun dispatchHero5Locate(enabled: Boolean) {
        locateExecutor.execute {
            var conn: HttpURLConnection? = null
            try {
                val url = "http://10.5.5.9/gp/gpControl/command/system/locate?p=${if (enabled) 1 else 0}"
                conn = (URL(url).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 2000
                    readTimeout = 2000
                    requestMethod = "GET"
                }
                conn.responseCode
            } catch (_: Exception) {
            } finally {
                conn?.disconnect()
            }
        }
    }

    private fun cancelCountdown(emitEvent: Boolean) {
        clearCountdownTimerOnly()
        if (emitEvent) {
            NativeEventBus.emit("countdown_cancelled")
        }
        stopIfIdle()
    }

    private fun abortCountdownWithError(message: String) {
        clearCountdownTimerOnly()
        postAlertNotification("Delayed Capture Aborted", message)
        NativeEventBus.emit("countdown_error", mapOf("message" to message))
        stopIfIdle()
    }

    private fun pingHero5Status(): Boolean {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL("http://10.5.5.9/gp/gpControl/status").openConnection() as HttpURLConnection).apply {
                connectTimeout = 4000
                readTimeout = 4000
                requestMethod = "GET"
            }
            conn.responseCode in 200..299
        } catch (_: Exception) {
            false
        } finally {
            conn?.disconnect()
        }
    }

    private fun triggerHero5Shutter(): Boolean {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL("http://10.5.5.9/gp/gpControl/command/shutter?p=1").openConnection() as HttpURLConnection).apply {
                connectTimeout = 5000
                readTimeout = 5000
                requestMethod = "GET"
            }
            conn.responseCode in 200..299
        } catch (_: Exception) {
            false
        } finally {
            conn?.disconnect()
        }
    }

    private fun playCountdownCue(finalTrigger: Boolean) {
        try {
            val tone = if (finalTrigger) ToneGenerator.TONE_PROP_BEEP2 else ToneGenerator.TONE_PROP_BEEP
            val durMs = if (finalTrigger) 220 else 110
            val tg = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 75)
            tg.startTone(tone, durMs)
            scheduler.schedule({
                try {
                    tg.release()
                } catch (_: Exception) {
                }
            }, 350, TimeUnit.MILLISECONDS)
        } catch (_: Exception) {
        }

        try {
            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vm.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }
            val effect = VibrationEffect.createOneShot(
                if (finalTrigger) 160L else 60L,
                VibrationEffect.DEFAULT_AMPLITUDE
            )
            vibrator.vibrate(effect)
        } catch (_: Exception) {
        }
    }

    private fun formatCountdown(seconds: Int): String {
        val m = seconds / 60
        val s = seconds % 60
        return if (m > 0) "${m}m ${s.toString().padStart(2, '0')}s" else "${s}s"
    }

    private fun acquireWakeLock(seconds: Int) {
        releaseWakeLock()
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Hero5Remote::CountdownLock").apply {
                acquire((seconds + 30) * 1000L)
            }
        } catch (_: Exception) {
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Exception) {
        }
        wakeLock = null
    }

    private fun stopIfIdle() {
        if (!isDownloading.get() && downloadQueue.isEmpty() && countdownFuture == null) {
            try {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } catch (_: Exception) {
            }
            stopSelf()
        }
    }

    override fun onDestroy() {
        clearCountdownTimerOnly()
        downloadExecutor.shutdownNow()
        locateExecutor.shutdownNow()
        scheduler.shutdownNow()
        super.onDestroy()
    }
}
