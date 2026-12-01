package com.hero5remote.hero5_remote

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiNetworkSpecifier
import android.os.Handler
import android.os.Looper

/**
 * Android 10+ (API 29+) GoPro Wi-Fi AP manager:
 * - Joins the camera's local Wi-Fi AP via WifiNetworkSpecifier
 * - Binds the app process to that Wi-Fi Network so HTTP requests to 10.5.5.9
 *   and ExoPlayer LRV streaming don't get hijacked by cellular mobile data
 * - Also supports binding to an already-connected GoPro Wi-Fi network (Manual Fallback)
 */
class GoProWifiManager(context: Context) {

    private val connectivityManager =
        context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    private val mainHandler = Handler(Looper.getMainLooper())

    private var activeCallback: ConnectivityManager.NetworkCallback? = null

    fun connectToWifiAp(
        ssid: String,
        password: String,
        onConnected: () -> Unit,
        onError: (String) -> Unit
    ) {
        unbindNetwork()

        val specifierBuilder = WifiNetworkSpecifier.Builder().setSsid(ssid)
        if (password.isNotEmpty()) {
            specifierBuilder.setWpa2Passphrase(password)
        }

        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .setNetworkSpecifier(specifierBuilder.build())
            .build()

        var resolved = false
        val timeout = Runnable {
            if (!resolved) {
                resolved = true
                unbindNetwork()
                onError("Timed out joining GoPro Wi-Fi '$ssid'. Approve the Android Wi-Fi connection dialog or connect manually.")
            }
        }
        mainHandler.postDelayed(timeout, 25000)

        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                connectivityManager.bindProcessToNetwork(network)
                if (!resolved) {
                    resolved = true
                    mainHandler.removeCallbacks(timeout)
                    mainHandler.post { onConnected() }
                }
            }

            override fun onUnavailable() {
                if (!resolved) {
                    resolved = true
                    mainHandler.removeCallbacks(timeout)
                    unbindNetwork()
                    mainHandler.post {
                        onError("Could not join GoPro Wi-Fi '$ssid'. Check that camera Wi-Fi is on and accept the system prompt.")
                    }
                }
            }

            override fun onLost(network: Network) {
                connectivityManager.bindProcessToNetwork(null)
                NativeEventBus.emit("wifi_lost", mapOf("ssid" to ssid))
            }
        }

        activeCallback = callback
        try {
            connectivityManager.requestNetwork(request, callback)
        } catch (e: Exception) {
            resolved = true
            mainHandler.removeCallbacks(timeout)
            onError("Failed to request GoPro Wi-Fi: ${e.message}")
        }
    }

    /**
     * Manual Wi-Fi fallback: binds process sockets to whichever Wi-Fi network
     * the phone is already connected to in Android Settings.
     */
    fun bindExistingWifiNetwork(): Boolean {
        val networks = connectivityManager.allNetworks
        for (net in networks) {
            val caps = connectivityManager.getNetworkCapabilities(net) ?: continue
            if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                connectivityManager.bindProcessToNetwork(net)
                return true
            }
        }
        return false
    }

    fun unbindNetwork() {
        val cb = activeCallback
        activeCallback = null
        if (cb != null) {
            try {
                connectivityManager.unregisterNetworkCallback(cb)
            } catch (_: Exception) {
            }
        }
        try {
            connectivityManager.bindProcessToNetwork(null)
        } catch (_: Exception) {
        }
    }
}
