package com.hero5remote.hero5_remote

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.view.Surface
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.ts.DefaultTsPayloadReaderFactory
import io.flutter.view.TextureRegistry
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * Low-latency GoPro Hero 5 Black Live Viewfinder Player:
 * - Triggers `gp/gpControl/execute?p1=gpStream&a1=proto_v2&c1=restart`
 * - Ingests UDP MPEG-TS stream on port 8554 via [GoProUdpDataSource] + Media3 [ExoPlayer]
 * - Renders directly into a Flutter [TextureRegistry.SurfaceTextureEntry] (zero FFmpeg/VLC bloat!)
 */
@UnstableApi
class GoProPreviewPlayer(
    private val context: Context,
    private val textureRegistry: TextureRegistry
) {
    companion object {
        private const val STREAM_RESTART_URL =
            "http://10.5.5.9/gp/gpControl/execute?p1=gpStream&a1=proto_v2&c1=restart"
        private const val STREAM_STOP_URL =
            "http://10.5.5.9/gp/gpControl/execute?p1=gpStream&a1=proto_v2&c1=stop"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val httpExecutor = Executors.newSingleThreadExecutor()

    private var surfaceEntry: TextureRegistry.SurfaceTextureEntry? = null
    private var surface: Surface? = null
    private var exoPlayer: ExoPlayer? = null
    private var generation = 0

    fun start(
        onStarted: (Long) -> Unit,
        onError: (String) -> Unit
    ) {
        stopInternal(sendCameraStop = false)
        val currentGen = ++generation

        NativeEventBus.emit("preview_state", mapOf("state" to "starting"))

        // 1. Allocate Flutter SurfaceTexture on main thread immediately
        val entry = textureRegistry.createSurfaceTexture()
        val surf = Surface(entry.surfaceTexture())
        surfaceEntry = entry
        surface = surf
        val textureId = entry.id()

        // 2. Tell HERO5 Black to start/restart its UDP preview stream on background thread,
        //    then attach low-latency Media3 ExoPlayer on main thread
        httpExecutor.execute {
            val startedOnCamera = sendStreamCommand(STREAM_RESTART_URL)
            mainHandler.post {
                if (currentGen != generation) return@post
                if (!startedOnCamera) {
                    stopInternal(sendCameraStop = false)
                    val msg = "HERO5 Black did not accept live stream start command."
                    NativeEventBus.emit("preview_state", mapOf("state" to "error", "message" to msg))
                    onError(msg)
                    return@post
                }

                try {
                    val loadControl = DefaultLoadControl.Builder()
                        .setBufferDurationsMs(
                            /* minBufferMs = */ 250,
                            /* maxBufferMs = */ 650,
                            /* bufferForPlaybackMs = */ 150,
                            /* bufferForPlaybackAfterRebufferMs = */ 250
                        )
                        .build()

                    val dataSourceFactory = DataSource.Factory { GoProUdpDataSource() }
                    val extractorsFactory = DefaultExtractorsFactory()
                        .setTsExtractorFlags(
                            DefaultTsPayloadReaderFactory.FLAG_ALLOW_NON_IDR_KEYFRAMES or
                                DefaultTsPayloadReaderFactory.FLAG_DETECT_ACCESS_UNITS
                        )

                    val mediaSource = ProgressiveMediaSource.Factory(
                        dataSourceFactory,
                        extractorsFactory
                    ).createMediaSource(MediaItem.fromUri(Uri.parse("udp://@:8554")))

                    val player = ExoPlayer.Builder(context)
                        .setLoadControl(loadControl)
                        .build()

                    player.volume = 0f // Viewfinder preview is muted by default
                    player.setVideoSurface(surf)
                    player.addListener(object : Player.Listener {
                        override fun onRenderedFirstFrame() {
                            if (currentGen != generation) return
                            NativeEventBus.emit("preview_state", mapOf("state" to "streaming"))
                        }

                        override fun onVideoSizeChanged(videoSize: VideoSize) {
                            if (currentGen != generation) return
                            if (videoSize.width > 0 && videoSize.height > 0) {
                                entry.surfaceTexture().setDefaultBufferSize(
                                    videoSize.width,
                                    videoSize.height
                                )
                                NativeEventBus.emit(
                                    "preview_video_size",
                                    mapOf(
                                        "width" to videoSize.width,
                                        "height" to videoSize.height
                                    )
                                )
                            }
                        }

                        override fun onPlayerError(error: PlaybackException) {
                            if (currentGen != generation) return
                            NativeEventBus.emit(
                                "preview_state",
                                mapOf(
                                    "state" to "error",
                                    "message" to (error.message ?: "Live preview stream interrupted")
                                )
                            )
                        }
                    })

                    player.setMediaSource(mediaSource)
                    player.prepare()
                    player.playWhenReady = true
                    exoPlayer = player

                    onStarted(textureId)
                } catch (e: Exception) {
                    stopInternal(sendCameraStop = false)
                    val msg = "Failed to initialize live preview player: ${e.message}"
                    NativeEventBus.emit("preview_state", mapOf("state" to "error", "message" to msg))
                    onError(msg)
                }
            }
        }
    }

    fun stop(sendCameraStop: Boolean = true) {
        stopInternal(sendCameraStop = sendCameraStop)
        NativeEventBus.emit("preview_state", mapOf("state" to "stopped"))
    }

    private fun stopInternal(sendCameraStop: Boolean) {
        generation++
        try {
            exoPlayer?.stop()
            exoPlayer?.clearVideoSurface()
            exoPlayer?.release()
        } catch (_: Exception) {
        }
        exoPlayer = null

        try {
            surface?.release()
        } catch (_: Exception) {
        }
        surface = null

        try {
            surfaceEntry?.release()
        } catch (_: Exception) {
        }
        surfaceEntry = null

        if (sendCameraStop) {
            httpExecutor.execute { sendStreamCommand(STREAM_STOP_URL) }
        }
    }

    private fun sendStreamCommand(urlStr: String): Boolean {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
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

    fun dispose() {
        stopInternal(sendCameraStop = false)
        httpExecutor.shutdownNow()
    }
}
