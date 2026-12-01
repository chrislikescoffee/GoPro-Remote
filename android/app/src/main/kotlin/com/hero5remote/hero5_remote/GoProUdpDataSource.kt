package com.hero5remote.hero5_remote

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSpec
import java.io.IOException
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.InetSocketAddress
import java.nio.charset.StandardCharsets
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.min

/**
 * Live telemetry counters for GoPro HERO5 Black UDP preview troubleshooting.
 */
object PreviewDiagnostics {
    @Volatile var socketBound: Boolean = false
    @Volatile var streamRestartHttpCode: Int = 0
    @Volatile var firstPacketHex: String = ""
    @Volatile var lastError: String = ""
    @Volatile var playbackState: String = "IDLE"
    @Volatile var tracksSummary: String = ""
    @Volatile var videoSize: String = ""
    @Volatile var renderedFirstFrame: Boolean = false
    val seenPids = java.util.Collections.synchronizedSet(LinkedHashSet<String>())
    val pmtStreams = java.util.Collections.synchronizedList(ArrayList<String>())
    val keepAlivesSent = AtomicLong(0)
    val packetsReceived = AtomicLong(0)
    val bytesReceived = AtomicLong(0)
    val strippedHeaderPackets = AtomicLong(0)
    val droppedNonTsPackets = AtomicLong(0)

    fun reset() {
        socketBound = false
        streamRestartHttpCode = 0
        firstPacketHex = ""
        lastError = ""
        playbackState = "IDLE"
        tracksSummary = ""
        videoSize = ""
        renderedFirstFrame = false
        seenPids.clear()
        pmtStreams.clear()
        keepAlivesSent.set(0)
        packetsReceived.set(0)
        bytesReceived.set(0)
        strippedHeaderPackets.set(0)
        droppedNonTsPackets.set(0)
    }

    fun recordPid(pid: Int) {
        if (seenPids.size < 16) {
            seenPids.add(String.format("0x%04X", pid))
        }
    }

    fun recordPmtStream(streamType: Int) {
        if (pmtStreams.size < 16) {
            pmtStreams.add(String.format("0x%02X", streamType))
        }
    }

    fun snapshot(): Map<String, Any> = mapOf(
        "socketBound" to socketBound,
        "streamRestartHttpCode" to streamRestartHttpCode,
        "playbackState" to playbackState,
        "renderedFirstFrame" to renderedFirstFrame,
        "videoSize" to videoSize,
        "tracksSummary" to tracksSummary,
        "seenPids" to seenPids.joinToString(", "),
        "pmtStreams" to pmtStreams.joinToString(", "),
        "keepAlivesSent" to keepAlivesSent.get(),
        "packetsReceived" to packetsReceived.get(),
        "bytesReceived" to bytesReceived.get(),
        "strippedHeaderPackets" to strippedHeaderPackets.get(),
        "droppedNonTsPackets" to droppedNonTsPackets.get(),
        "firstPacketHex" to firstPacketHex,
        "lastError" to lastError
    )
}

/**
 * Custom Media3 DataSource for GoPro Hero 5 Black live preview:
 * - Binds a single UDP socket on local port 8554 (reuseAddress = true)
 * - Immediately sends GoPro's `_GPHD_:0:0:2:0.000000\n` keep-alive to 10.5.5.9:8554
 *   and repeats every 2.5 seconds from that exact socket
 * - Strips HERO5's 12-byte proprietary UDP header (`4C 00 ...`) and drops any non-MPEG-TS
 *   packets so Media3's TsExtractor receives pure 188-byte `0x47`-aligned TS frames
 */
@UnstableApi
class GoProUdpDataSource(
    private val listenPort: Int = 8554,
    private val cameraHost: String = "10.5.5.9",
    private val socketTimeoutMs: Int = 10000
) : BaseDataSource(/* isNetwork = */ true) {

    companion object {
        private val KEEP_ALIVE_BYTES = "_GPHD_:0:0:2:0.000000\n".toByteArray(StandardCharsets.US_ASCII)
        private const val MAX_PACKET_SIZE = 4096
        private const val TS_SYNC_BYTE: Byte = 0x47
        private const val TS_PACKET_SIZE = 188
    }

    private var uri: Uri? = null
    private var socket: DatagramSocket? = null
    private val packetBuffer = ByteArray(MAX_PACKET_SIZE)
    private val packet = DatagramPacket(packetBuffer, packetBuffer.size)
    private var payloadOffset = 0
    private var payloadLength = 0
    private var payloadRemaining = 0
    private var opened = false

    private val keepAliveRunning = AtomicBoolean(false)
    private var keepAliveThread: Thread? = null

    override fun open(dataSpec: DataSpec): Long {
        uri = dataSpec.uri
        transferInitializing(dataSpec)

        try {
            val sock = DatagramSocket(null).apply {
                reuseAddress = true
                receiveBufferSize = 512 * 1024
                soTimeout = socketTimeoutMs
                bind(InetSocketAddress(listenPort))
            }
            socket = sock
            opened = true
            payloadOffset = 0
            payloadLength = 0
            payloadRemaining = 0
            PreviewDiagnostics.socketBound = true

            sendKeepAliveOnce(sock)
            startKeepAliveLoop(sock)
            transferStarted(dataSpec)
            return C.LENGTH_UNSET.toLong()
        } catch (e: Exception) {
            PreviewDiagnostics.lastError = "Socket bind error: ${e.message}"
            close()
            throw IOException("Failed to open GoPro UDP stream on port $listenPort: ${e.message}", e)
        }
    }

    private fun sendKeepAliveOnce(sock: DatagramSocket) {
        try {
            val cameraAddr = InetAddress.getByName(cameraHost)
            val kaPacket = DatagramPacket(
                KEEP_ALIVE_BYTES,
                KEEP_ALIVE_BYTES.size,
                cameraAddr,
                listenPort
            )
            sock.send(kaPacket)
            PreviewDiagnostics.keepAlivesSent.incrementAndGet()
        } catch (_: Exception) {
        }
    }

    private fun startKeepAliveLoop(sock: DatagramSocket) {
        keepAliveRunning.set(true)
        val thread = Thread({
            while (keepAliveRunning.get() && !sock.isClosed) {
                try {
                    Thread.sleep(2500)
                    if (!keepAliveRunning.get() || sock.isClosed) break
                    sendKeepAliveOnce(sock)
                } catch (_: InterruptedException) {
                    break
                } catch (_: Exception) {
                }
            }
        }, "GoProUdpKeepAlive").apply {
            isDaemon = true
            start()
        }
        keepAliveThread = thread
    }

    /**
     * Returns byte offset of first valid 0x47 MPEG-TS sync byte, or -1 if not a TS packet.
     */
    private fun findTsSyncOffset(buf: ByteArray, len: Int): Int {
        if (len < TS_PACKET_SIZE) return -1
        // Raw MPEG-TS
        if (buf[0] == TS_SYNC_BYTE && (len == TS_PACKET_SIZE || buf[TS_PACKET_SIZE] == TS_SYNC_BYTE)) {
            return 0
        }
        // GoPro HERO5 12-byte proprietary UDP header before 7 x 188-byte TS packets
        if (len >= 12 + TS_PACKET_SIZE && buf[12] == TS_SYNC_BYTE) {
            return 12
        }
        val maxScan = min(len - TS_PACKET_SIZE, 32)
        for (i in 0..maxScan) {
            if (buf[i] == TS_SYNC_BYTE) {
                if (i + TS_PACKET_SIZE < len && buf[i + TS_PACKET_SIZE] == TS_SYNC_BYTE) return i
            }
        }
        return -1
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (length == 0) return 0
        while (payloadRemaining == 0) {
            val sock = socket ?: return C.RESULT_END_OF_INPUT
            try {
                packet.length = packetBuffer.size
                sock.receive(packet)
            } catch (e: Exception) {
                if (!opened) return C.RESULT_END_OF_INPUT
                PreviewDiagnostics.lastError = "UDP receive timeout/error: ${e.message}"
                throw IOException("GoPro UDP stream read error: ${e.message}", e)
            }

            val rawLen = packet.length
            if (rawLen <= 0) continue

            val pktNum = PreviewDiagnostics.packetsReceived.incrementAndGet()
            PreviewDiagnostics.bytesReceived.addAndGet(rawLen.toLong())
            if (pktNum == 1L) {
                val previewLen = min(rawLen, 20)
                PreviewDiagnostics.firstPacketHex = (0 until previewLen).joinToString(" ") { idx ->
                    String.format("%02X", packetBuffer[idx])
                }
            }

            val syncOffset = findTsSyncOffset(packetBuffer, rawLen)
            if (syncOffset < 0) {
                PreviewDiagnostics.droppedNonTsPackets.incrementAndGet()
                continue
            }
            if (syncOffset > 0) {
                PreviewDiagnostics.strippedHeaderPackets.incrementAndGet()
            }
            val availableTs = rawLen - syncOffset
            // Trim to whole 188-byte MPEG-TS frames so byte alignment never drifts
            val alignedLen = (availableTs / TS_PACKET_SIZE) * TS_PACKET_SIZE
            if (alignedLen <= 0) {
                PreviewDiagnostics.droppedNonTsPackets.incrementAndGet()
                continue
            }

            // Record observed MPEG-TS PIDs (13-bit PID in bytes 1..2 of each 188-byte TS packet)
            if (PreviewDiagnostics.seenPids.size < 16) {
                var pos = syncOffset
                val end = syncOffset + alignedLen
                while (pos + 3 <= end) {
                    if (packetBuffer[pos] == TS_SYNC_BYTE) {
                        val pid = ((packetBuffer[pos + 1].toInt() and 0x1F) shl 8) or
                            (packetBuffer[pos + 2].toInt() and 0xFF)
                        PreviewDiagnostics.recordPid(pid)
                    }
                    pos += TS_PACKET_SIZE
                }
            }

            payloadOffset = syncOffset
            payloadLength = alignedLen
            payloadRemaining = alignedLen
            bytesTransferred(alignedLen)
        }

        val readPos = payloadOffset + (payloadLength - payloadRemaining)
        val bytesToRead = min(payloadRemaining, length)
        System.arraycopy(packetBuffer, readPos, buffer, offset, bytesToRead)
        payloadRemaining -= bytesToRead
        return bytesToRead
    }

    override fun getUri(): Uri? = uri

    override fun close() {
        keepAliveRunning.set(false)
        keepAliveThread?.interrupt()
        keepAliveThread = null
        uri = null
        payloadRemaining = 0
        PreviewDiagnostics.socketBound = false

        val sock = socket
        socket = null
        try {
            sock?.close()
        } catch (_: Exception) {
        }

        if (opened) {
            opened = false
            transferEnded()
        }
    }
}
