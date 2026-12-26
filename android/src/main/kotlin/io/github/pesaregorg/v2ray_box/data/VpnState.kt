package io.github.pesaregorg.v2ray_box.data

import android.os.Handler
import android.os.Looper
import android.util.Log
import io.github.pesaregorg.v2ray_box.Status
import io.github.pesaregorg.v2ray_box.TAG
import java.util.concurrent.CopyOnWriteArraySet

/** Receives connection events on the main thread. */
internal interface StateListener {
    fun onStatus(status: Status) {}
    fun onStats(stats: Map<String, Long>) {}
    fun onAlert(type: String, message: String?) {}
    fun onLog(line: String) {}
    fun onLogsCleared() {}
}

/**
 * Live state shared by the service, the plugin and the tile. They all run in
 * the app's main process, so a restarted Flutter engine finds it unchanged.
 */
internal object VpnState {
    val main = Handler(Looper.getMainLooper())
    val listeners = CopyOnWriteArraySet<StateListener>()

    /** Written on the main thread only. */
    @Volatile
    var status = Status.stopped
        private set

    fun setStatus(value: Status) {
        if (status == value) return
        Log.i(TAG, "Status: $status -> $value")
        status = value
        listeners.forEach { it.onStatus(value) }
    }

    fun emitStats(stats: Map<String, Long>) = main.post { listeners.forEach { it.onStats(stats) } }

    fun alert(type: String, message: String?) {
        Log.w(TAG, "Alert $type: $message")
        Logs.add("$type: $message")
        main.post { listeners.forEach { it.onAlert(type, message) } }
    }
}

/** The last lines of core and service output. */
internal object Logs {
    private const val CAPACITY = 500
    private val lines = ArrayDeque<String>()

    // Lines not yet delivered. A core at debug level writes far faster than
    // the UI reads, so they are delivered in batches and the oldest are dropped.
    private val pending = ArrayDeque<String>()

    fun add(line: String) = synchronized(this) {
        if (line.isBlank()) return
        lines.push(line)
        if (pending.isEmpty()) VpnState.main.post(::deliver)
        pending.push(line)
    }

    fun snapshot(): List<String> = synchronized(this) { lines.toList() }

    fun clear() {
        synchronized(this) {
            lines.clear()
            pending.clear()
        }
        VpnState.main.post { VpnState.listeners.forEach { it.onLogsCleared() } }
    }

    private fun deliver() {
        val batch = synchronized(this) { pending.toList().also { pending.clear() } }
        for (line in batch) VpnState.listeners.forEach { it.onLog(line) }
    }

    private fun ArrayDeque<String>.push(line: String) {
        if (size == CAPACITY) removeFirst()
        addLast(line)
    }
}
