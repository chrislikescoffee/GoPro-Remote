package com.hero5remote.hero5_remote

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import java.nio.charset.StandardCharsets
import java.util.UUID

/**
 * GoPro Hero 5 Black BLE GATT manager:
 * - Scans for GoPro BLE advertisement (0xFEA6 service UUID or "GoPro " name prefix)
 * - Connects GATT, reads Wi-Fi AP SSID (b5f90002) & Password (b5f90003)
 * - Enables notifications on Command Response (b5f90073) and writes Wi-Fi AP ON (03 17 01 01) to Command Write (b5f90072)
 */
@SuppressLint("MissingPermission")
class GoProBleManager(private val context: Context) {

    companion object {
        private val SERVICE_GOPRO_ADV: UUID = UUID.fromString("0000fea6-0000-1000-8000-00805f9b34fb")
        private val CHAR_WIFI_SSID: UUID = UUID.fromString("b5f90002-aa8d-11e3-9046-0002a5d5c51b")
        private val CHAR_WIFI_PASSWORD: UUID = UUID.fromString("b5f90003-aa8d-11e3-9046-0002a5d5c51b")
        private val CHAR_COMMAND_WRITE: UUID = UUID.fromString("b5f90072-aa8d-11e3-9046-0002a5d5c51b")
        private val CHAR_COMMAND_RESPONSE: UUID = UUID.fromString("b5f90073-aa8d-11e3-9046-0002a5d5c51b")
        private val CCCD_UUID: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")

        private val CMD_ENABLE_WIFI_AP = byteArrayOf(0x03, 0x17, 0x01, 0x01)
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val bluetoothManager = context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
    private val adapter: BluetoothAdapter? get() = bluetoothManager.adapter

    private var scanCallback: ScanCallback? = null
    private val seenAddresses = mutableSetOf<String>()
    private var activeGatt: BluetoothGatt? = null

    fun startScan(): Boolean {
        val btAdapter = adapter ?: return false
        if (!btAdapter.isEnabled) return false
        val scanner = btAdapter.bluetoothLeScanner ?: return false

        stopScan()
        seenAddresses.clear()

        val filters = listOf(
            ScanFilter.Builder().setServiceUuid(ParcelUuid(SERVICE_GOPRO_ADV)).build()
        )
        val settings = ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
            .build()

        val callback = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) {
                val device = result.device ?: return
                val address = device.address ?: return
                val name = result.scanRecord?.deviceName ?: device.name ?: "GoPro HERO5"
                if (seenAddresses.add(address)) {
                    NativeEventBus.emit(
                        "ble_device_found",
                        mapOf(
                            "address" to address,
                            "name" to name,
                            "rssi" to result.rssi
                        )
                    )
                }
            }

            override fun onScanFailed(errorCode: Int) {
                NativeEventBus.emit(
                    "ble_scan_error",
                    mapOf("message" to "BLE scan failed (code $errorCode)")
                )
            }
        }

        scanCallback = callback
        scanner.startScan(filters, settings, callback)
        return true
    }

    fun stopScan() {
        val cb = scanCallback ?: return
        scanCallback = null
        try {
            adapter?.bluetoothLeScanner?.stopScan(cb)
        } catch (_: Exception) {
        }
    }

    /**
     * Connects to the specified Hero 5 Black BLE MAC address, wakes its Wi-Fi AP,
     * and returns its Wi-Fi SSID and Password.
     */
    fun wakeAndReadWifiCredentials(
        address: String,
        onResult: (Map<String, String>) -> Unit,
        onError: (String) -> Unit
    ) {
        stopScan()
        val btAdapter = adapter
        if (btAdapter == null || !btAdapter.isEnabled) {
            onError("Bluetooth is turned off. Please enable Bluetooth and retry.")
            return
        }

        val device: BluetoothDevice = try {
            btAdapter.getRemoteDevice(address)
        } catch (e: Exception) {
            onError("Invalid Bluetooth camera address: ${e.message}")
            return
        }

        disconnectGatt()

        var finished = false
        var ssid: String? = null
        var password: String? = null

        val timeoutRunnable = Runnable {
            if (!finished) {
                finished = true
                disconnectGatt()
                onError("Timed out waking GoPro over Bluetooth. Ensure Connections > Wireless is enabled on your HERO5 Black.")
            }
        }
        mainHandler.postDelayed(timeoutRunnable, 18000)

        fun completeSuccess() {
            if (finished) return
            finished = true
            mainHandler.removeCallbacks(timeoutRunnable)
            val resolvedSsid = ssid ?: ""
            val resolvedPassword = password ?: ""
            // Keep brief delay so camera finishes bringing up Wi-Fi AP before closing GATT
            mainHandler.postDelayed({
                disconnectGatt()
                onResult(
                    mapOf(
                        "ssid" to resolvedSsid,
                        "password" to resolvedPassword
                    )
                )
            }, 900)
        }

        fun fail(msg: String) {
            if (finished) return
            finished = true
            mainHandler.removeCallbacks(timeoutRunnable)
            disconnectGatt()
            onError(msg)
        }

        val gattCallback = object : BluetoothGattCallback() {
            private var charSsid: BluetoothGattCharacteristic? = null
            private var charPass: BluetoothGattCharacteristic? = null
            private var charCmdWrite: BluetoothGattCharacteristic? = null
            private var charCmdResp: BluetoothGattCharacteristic? = null

            override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                if (newState == BluetoothProfile.STATE_CONNECTED) {
                    gatt.discoverServices()
                } else if (newState == BluetoothProfile.STATE_DISCONNECTED && !finished) {
                    fail("Disconnected from HERO5 BLE (status $status). Make sure the camera is paired or in Pairing Mode.")
                }
            }

            override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    fail("Failed to discover GoPro BLE services (status $status).")
                    return
                }
                for (service in gatt.services) {
                    for (ch in service.characteristics) {
                        when (ch.uuid) {
                            CHAR_WIFI_SSID -> charSsid = ch
                            CHAR_WIFI_PASSWORD -> charPass = ch
                            CHAR_COMMAND_WRITE -> charCmdWrite = ch
                            CHAR_COMMAND_RESPONSE -> charCmdResp = ch
                        }
                    }
                }
                val ssidChar = charSsid
                if (ssidChar != null) {
                    gatt.readCharacteristic(ssidChar)
                } else {
                    enableWifiAp(gatt)
                }
            }

            @Deprecated("Deprecated in API 33, retained for minSdk 29 compatibility")
            override fun onCharacteristicRead(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic,
                status: Int
            ) {
                val raw = characteristic.value ?: ByteArray(0)
                handleCharacteristicRead(gatt, characteristic, raw, status)
            }

            override fun onCharacteristicRead(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic,
                value: ByteArray,
                status: Int
            ) {
                handleCharacteristicRead(gatt, characteristic, value, status)
            }

            private fun handleCharacteristicRead(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic,
                value: ByteArray,
                status: Int
            ) {
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    fail("Could not read GoPro Wi-Fi credentials over BLE (status $status). Ensure Bluetooth pairing is accepted.")
                    return
                }
                val text = String(value, StandardCharsets.UTF_8).trim()
                when (characteristic.uuid) {
                    CHAR_WIFI_SSID -> {
                        ssid = text
                        val passChar = charPass
                        if (passChar != null) {
                            gatt.readCharacteristic(passChar)
                        } else {
                            enableWifiAp(gatt)
                        }
                    }
                    CHAR_WIFI_PASSWORD -> {
                        password = text
                        enableWifiAp(gatt)
                    }
                }
            }

            private fun enableWifiAp(gatt: BluetoothGatt) {
                val respChar = charCmdResp
                if (respChar != null) {
                    gatt.setCharacteristicNotification(respChar, true)
                    val cccd = respChar.getDescriptor(CCCD_UUID)
                    if (cccd != null) {
                        @Suppress("DEPRECATION")
                        cccd.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                        @Suppress("DEPRECATION")
                        gatt.writeDescriptor(cccd)
                        return
                    }
                }
                writeWifiOnCommand(gatt)
            }

            override fun onDescriptorWrite(
                gatt: BluetoothGatt,
                descriptor: BluetoothGattDescriptor,
                status: Int
            ) {
                writeWifiOnCommand(gatt)
            }

            private fun writeWifiOnCommand(gatt: BluetoothGatt) {
                val cmdChar = charCmdWrite
                if (cmdChar == null) {
                    completeSuccess()
                    return
                }
                @Suppress("DEPRECATION")
                cmdChar.value = CMD_ENABLE_WIFI_AP
                @Suppress("DEPRECATION")
                val ok = gatt.writeCharacteristic(cmdChar)
                if (!ok) {
                    fail("Failed to send Wi-Fi AP wake command to HERO5 Black.")
                }
            }

            override fun onCharacteristicWrite(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic,
                status: Int
            ) {
                if (characteristic.uuid == CHAR_COMMAND_WRITE) {
                    if (status == BluetoothGatt.GATT_SUCCESS) {
                        completeSuccess()
                    } else {
                        fail("HERO5 Black rejected Wi-Fi AP enable command (status $status).")
                    }
                }
            }
        }

        activeGatt = device.connectGatt(context, false, gattCallback, BluetoothDevice.TRANSPORT_LE)
    }

    fun disconnectGatt() {
        val gatt = activeGatt
        activeGatt = null
        try {
            gatt?.disconnect()
            gatt?.close()
        } catch (_: Exception) {
        }
    }
}
