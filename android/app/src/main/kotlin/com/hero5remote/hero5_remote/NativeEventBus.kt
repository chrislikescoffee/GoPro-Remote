package com.hero5remote.hero5_remote

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Thread-safe event broadcaster from native Android services/managers to Flutter EventChannel.
 */
object NativeEventBus {
    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    fun attach(sink: EventChannel.EventSink?) {
        eventSink = sink
    }

    fun emit(type: String, payload: Map<String, Any?> = emptyMap()) {
        val message = HashMap<String, Any?>(payload.size + 1)
        message["type"] = type
        message.putAll(payload)
        mainHandler.post {
            try {
                eventSink?.success(message)
            } catch (_: Exception) {
                // Ignore if Flutter engine detached while background service continues running
            }
        }
    }
}
