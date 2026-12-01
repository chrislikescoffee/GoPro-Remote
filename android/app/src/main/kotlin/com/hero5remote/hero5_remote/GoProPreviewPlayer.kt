package com.hero5remote.hero5_remote

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.SparseArray
import android.view.Surface
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.ts.DefaultTsPayloadReaderFactory
import androidx.media3.extractor.ts.TsExtractor
import androidx.media3.extractor.ts.TsPayloadReader
import io.flutter.view.TextureRegistry
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * Low-latency GoPro Hero 5 Black Live Viewfinder Player:
 * - Pre-sizes Flutter SurfaceTexture (848x480) and binds UDP :8554 FIRST
 * - Uses a dedicated MODE_SINGLE_PMT TsExtractor with a video-only TsPayloadReader.Factory
 *   that ONLY instantiates an H.264 (0x1B) video reader (ignoring AAC audio, GoPro GPMF
 *   metadata, ID3, and closed captions) so ProgressiveMediaPeriod.maybeFinishPrepare()
 *   NEVER blocks in STATE_BUFFERING waiting on unformatted auxiliary tracks.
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
        PreviewDiagnostics.reset()
        val currentGen = ++generation

        NativeEventBus.emit("preview_state", mapOf("state" to "starting"))

        try {
            // 1. Allocate Flutter SurfaceTexture with HERO5 preview default buffer size (848x480)
            val entry = textureRegistry.createSurfaceTexture()
            entry.surfaceTexture().setDefaultBufferSize(848, 480)
            val surf = Surface(entry.surfaceTexture())
            surfaceEntry = entry
            surface = surf
            val textureId = entry.id()

            val loadControl = DefaultLoadControl.Builder()
                .setBufferDurationsMs(
                    /* minBufferMs = */ 150,
                    /* maxBufferMs = */ 800,
                    /* bufferForPlaybackMs = */ 100,
                    /* bufferForPlaybackAfterRebufferMs = */ 150
                )
                .build()

            val dataSourceFactory = DataSource.Factory { GoProUdpDataSource() }

            // Strictly H.264 video-only payload reader factory: guarantees ONLY ONE SampleQueue
            // exists in ProgressiveMediaPeriod, preventing auxiliary GoPro metadata/audio PIDs
            // from holding maybeFinishPrepare() in STATE_BUFFERING forever.
            val videoOnlyPayloadFactory = object : TsPayloadReader.Factory {
                private val delegate = DefaultTsPayloadReaderFactory(
                    DefaultTsPayloadReaderFactory.FLAG_ALLOW_NON_IDR_KEYFRAMES or
                        DefaultTsPayloadReaderFactory.FLAG_DETECT_ACCESS_UNITS or
                        DefaultTsPayloadReaderFactory.FLAG_OVERRIDE_CAPTION_DESCRIPTORS,
                    emptyList()
                )

                override fun createInitialPayloadReaders(): SparseArray<TsPayloadReader> =
                    SparseArray()

                override fun createPayloadReader(
                    streamType: Int,
                    esInfo: TsPayloadReader.EsInfo
                ): TsPayloadReader? {
                    PreviewDiagnostics.recordPmtStream(streamType)
                    return if (streamType == TsExtractor.TS_STREAM_TYPE_H264) {
                        delegate.createPayloadReader(streamType, esInfo)
                    } else {
                        null
                    }
                }
            }

            val extractorsFactory = ExtractorsFactory {
                arrayOf(
                    TsExtractor(
                        TsExtractor.MODE_SINGLE_PMT,
                        TsExtractor.FLAG_EMIT_RAW_SUBTITLE_DATA,
                        SubtitleParser.Factory.UNSUPPORTED,
                        TimestampAdjuster(0),
                        videoOnlyPayloadFactory,
                        TsExtractor.DEFAULT_TIMESTAMP_SEARCH_BYTES
                    )
                )
            }

            val mediaItem = MediaItem.Builder()
                .setUri(Uri.parse("udp://@:8554"))
                .setMimeType(MimeTypes.VIDEO_MP2T)
                .build()

            val mediaSource = ProgressiveMediaSource.Factory(
                dataSourceFactory,
                extractorsFactory
            ).createMediaSource(mediaItem)

            val player = ExoPlayer.Builder(context)
                .setLoadControl(loadControl)
                .build()

            player.trackSelectionParameters = player.trackSelectionParameters
                .buildUpon()
                .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true)
                .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                .setTrackTypeDisabled(C.TRACK_TYPE_METADATA, true)
                .build()

            player.volume = 0f
            player.setVideoSurface(surf)
            player.addListener(object : Player.Listener {
                override fun onPlaybackStateChanged(playbackState: Int) {
                    if (currentGen != generation) return
                    val stateName = when (playbackState) {
                        Player.STATE_IDLE -> "IDLE"
                        Player.STATE_BUFFERING -> "BUFFERING"
                        Player.STATE_READY -> "READY"
                        Player.STATE_ENDED -> "ENDED"
                        else -> "UNKNOWN($playbackState)"
                    }
                    PreviewDiagnostics.playbackState = stateName
                    if (playbackState == Player.STATE_READY && player.videoSize.width > 0) {
                        NativeEventBus.emit("preview_state", mapOf("state" to "streaming"))
                    }
                }

                override fun onTracksChanged(tracks: Tracks) {
                    if (currentGen != generation) return
                    val summary = tracks.groups.joinToString("; ") { grp ->
                        val fmt = if (grp.length > 0) grp.getTrackFormat(0) else null
                        "${fmt?.sampleMimeType ?: "type=${grp.type}"}(${fmt?.width ?: 0}x${fmt?.height ?: 0},sel=${grp.isSelected})"
                    }
                    PreviewDiagnostics.tracksSummary = summary
                }

                override fun onRenderedFirstFrame() {
                    if (currentGen != generation) return
                    PreviewDiagnostics.renderedFirstFrame = true
                    NativeEventBus.emit("preview_state", mapOf("state" to "streaming"))
                }

                override fun onVideoSizeChanged(videoSize: VideoSize) {
                    if (currentGen != generation) return
                    if (videoSize.width > 0 && videoSize.height > 0) {
                        PreviewDiagnostics.videoSize = "${videoSize.width}x${videoSize.height}"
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
                    val msg = error.message ?: "Live preview stream interrupted"
                    PreviewDiagnostics.lastError = "ExoPlayer: $msg (${error.errorCodeName})"
                    NativeEventBus.emit(
                        "preview_state",
                        mapOf(
                            "state" to "error",
                            "message" to msg
                        )
                    )
                }
            })

            player.setMediaSource(mediaSource)
            player.prepare()
            player.playWhenReady = true
            exoPlayer = player

            onStarted(textureId)

            // 2. Wait briefly for UDP socket to bind, then tell HERO5 Black to start streaming!
            httpExecutor.execute {
                try {
                    Thread.sleep(180)
                } catch (_: InterruptedException) {
                    return@execute
                }
                if (currentGen != generation) return@execute
                val code = sendStreamCommand(STREAM_RESTART_URL)
                PreviewDiagnostics.streamRestartHttpCode = code
                if (code !in 200..299 && currentGen == generation) {
                    val msg = "HERO5 stream restart failed (HTTP $code)"
                    PreviewDiagnostics.lastError = msg
                    mainHandler.post {
                        if (currentGen != generation) return@post
                        NativeEventBus.emit("preview_state", mapOf("state" to "error", "message" to msg))
                    }
                }
            }
        } catch (e: Exception) {
            stopInternal(sendCameraStop = false)
            val msg = "Failed to initialize live preview player: ${e.message}"
            PreviewDiagnostics.lastError = msg
            NativeEventBus.emit("preview_state", mapOf("state" to "error", "message" to msg))
            onError(msg)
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

    private fun sendStreamCommand(urlStr: String): Int {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                connectTimeout = 5000
                readTimeout = 5000
                requestMethod = "GET"
            }
            conn.responseCode
        } catch (e: Exception) {
            PreviewDiagnostics.lastError = "HTTP stream cmd error: ${e.message}"
            -1
        } finally {
            conn?.disconnect()
        }
    }

    fun dispose() {
        stopInternal(sendCameraStop = false)
        httpExecutor.shutdownNow()
    }
}
