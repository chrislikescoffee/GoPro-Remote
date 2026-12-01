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
import kotlin.math.min

/**
 * Custom Media3 DataSource for GoPro Hero 5 Black live preview:
 * - Binds a single UDP socket on local port 8554 (reuseAddress = true)
 * - Sends the GoPro keep-alive packet (`_GPHD_:0:0:2:0.000000\n`) to 10.5.5.9:8554
 *   every 2.5 seconds from that exact socket so the camera keeps pushing MPEG-TS packets
 * - Streams received UDP datagram payloads straight into ExoPlayer's TsExtractor
 */
@UnstableApi
class GoProUdpDataSource(
    private val listenPort: Int = 8554,
    private val cameraHost: String = "10.5.5.9",
    private val socketTimeoutMs: Int = 6500
) : BaseDataSource(/* isNetwork = */ true) {

    companion object {
        private val KEEP_ALIVE_BYTES = "_GPHD_:0:0:2:0.000000\n".toByteArray(StandardCharsets.US_ASCII)
        private const val MAX_PACKET_SIZE = 4096
    }

    private var uri: Uri? = null
    private var socket: DatagramSocket? = null
    private val packetBuffer = ByteArray(MAX_PACKET_SIZE)
    private val packet = DatagramPacket(packetBuffer, packetBuffer.size)
    private var packetRemaining = 0
    private var opened = false

    private val keepAliveRunning = AtomicBoolean(false)
    private var keepAliveThread: Thread? = null

    override fun open(dataSpec: DataSpec): Long {
        uri = dataSpec.uri
        transferInitializing(dataSpec)

        try {
            val sock = DatagramSocket(null).apply {
                reuseAddress = true
                receiveBufferSize = 256 * 1024
                soTimeout = socketTimeoutMs
                bind(InetSocketAddress(listenPort))
            }
            socket = sock
            opened = true
            packetRemaining = 0

            startKeepAliveLoop(sock)
            transferStarted(dataSpec)
            return C.LENGTH_UNSET.toLong()
        } catch (e: Exception) {
            close()
            throw IOException("Failed to open GoPro UDP stream on port $listenPort: ${e.message}", e)
        }
    }

    private fun startKeepAliveLoop(sock: DatagramSocket) {
        keepAliveRunning.set(true)
        val thread = Thread({
            val cameraAddr = try {
                InetAddress.getByName(cameraHost)
            } catch (_: Exception) {
                null
            }
            while (keepAliveRunning.get() && !sock.isClosed) {
                try {
                    if (cameraAddr != null) {
                        val kaPacket = DatagramPacket(
                            KEEP_ALIVE_BYTES,
                            KEEP_ALIVE_BYTES.size,
                            cameraAddr,
                            listenPort
                        )
                        sock.send(kaPacket)
                    }
                    Thread.sleep(2500)
                } catch (_: InterruptedException) {
                    break
                } catch (_: Exception) {
                    // Transient send failure; retry next interval until closed
                }
            }
        }, "GoProUdpKeepAlive").apply {
            isDaemon = true
            start()
        }
        keepAliveThread = thread
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (length == 0) return 0
        if (packetRemaining == 0) {
            val sock = socket ?: return C.RESULT_END_OF_INPUT
            try {
                packet.length = packetBuffer.size
                sock.receive(packet)
            } catch (e: Exception) {
                if (!opened) return C.RESULT_END_OF_INPUT
                throw IOException("GoPro UDP stream read error: ${e.message}", e)
            }
            packetRemaining = packet.length
            bytesTransferred(packetRemaining)
        }

        val packetOffset = packet.length - packetRemaining
        val bytesToRead = min(packetRemaining, length)
        System.arraycopy(packetBuffer, packetOffset, buffer, offset, bytesToRead)
        packetRemaining -= bytesToRead
        return bytesToRead
    }

    override fun getUri(): Uri? = uri

    override fun close() {
        keepAliveRunning.set(false)
        keepAliveThread?.interrupt()
        keepAliveThread = null
        uri = null
        packetRemaining = 0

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
