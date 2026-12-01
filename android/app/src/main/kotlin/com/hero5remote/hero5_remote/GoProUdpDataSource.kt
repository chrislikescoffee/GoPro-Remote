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
    val keepAlivesSent = AtomicLong(0)
    val packetsReceived = AtomicLong(0)
    val bytesReceived = AtomicLong(0)
    val strippedHeaderPackets = AtomicLong(0)

    fun reset() {
        socketBound = false
        streamRestartHttpCode = 0
        firstPacketHex = ""
        lastError = ""
        keepAlivesSent.set(0)
        packetsReceived.set(0)
        bytesReceived.set(0)
        strippedHeaderPackets.set(0)
    }

    fun snapshot(): Map<String, Any> = mapOf(
        "socketBound" to socketBound,
        "streamRestartHttpCode" to streamRestartHttpCode,
        "keepAlivesSent" to keepAlivesSent.get(),
        "packetsReceived" to packetsReceived.get(),
        "bytesReceived" to bytesReceived.get(),
        "strippedHeaderPackets" to strippedHeaderPackets.get(),
        "firstPacketHex" to firstPacketHex,
        "lastError" to lastError
    )
}

/**
 * Custom Media3 DataSource for GoPro Hero 5 Black live preview:
 * - Binds a single UDP socket on local port 8554 (reuseAddress = true)
 * - Immediately sends GoPro's `_GPHD_:0:0:2:0.000000\n` keep-alive to 10.5.5.9:8554
 *   and repeats every 2.5 seconds from that exact socket
 * - Automatically detects & strips HERO5's 12-byte RTP/proprietary header when present
 *   so every MPEG-TS payload delivered to Media3's TsExtractor aligns cleanly on sync byte 0x47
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

            // Send first keep-alive immediately so camera registers our bound UDP port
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

    private fun findTsSyncOffset(buf: ByteArray, len: Int): Int {
        if (len <= 0) return 0
        // Fast path: raw MPEG-TS starts directly with 0x47
        if (buf[0] == TS_SYNC_BYTE) return 0
        // GoPro HERO5 RTP/proprietary 12-byte header before MPEG-TS
        if (len > 12 && buf[12] == TS_SYNC_BYTE) return 12
        // Scan first 32 bytes for a valid 0x47 sync byte (preferring 188-byte stride match)
        val maxScan = min(len - 1, 32)
        for (i in 1..maxScan) {
            if (buf[i] == TS_SYNC_BYTE) {
                if (i + 188 < len && buf[i + 188] == TS_SYNC_BYTE) return i
            }
        }
        for (i in 1..maxScan) {
            if (buf[i] == TS_SYNC_BYTE) return i
        }
        return 0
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
            if (syncOffset > 0) {
                PreviewDiagnostics.strippedHeaderPackets.incrementAndGet()
            }
            payloadOffset = syncOffset
            payloadLength = rawLen - syncOffset
            payloadRemaining = payloadLength
            if (payloadRemaining > 0) {
                bytesTransferred(payloadRemaining)
            }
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
