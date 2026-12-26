package io.github.pesaregorg.v2ray_box.service

import android.util.JsonReader
import android.util.Log
import io.github.pesaregorg.v2ray_box.StatsSpec
import io.github.pesaregorg.v2ray_box.TAG
import io.github.pesaregorg.v2ray_box.reason
import java.io.IOException
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

internal class Sample(
    val upTotal: Long,
    val downTotal: Long,
    val connections: Long? = null,
)

/** One reading, with the traffic and the speed since the previous one. */
internal class Traffic(
    val sample: Sample,
    val upDelta: Long,
    val downDelta: Long,
    val upSpeed: Long,
    val downSpeed: Long,
)

/**
 * Reads the core's counters once per second (`CONTRACT.md` 4.4). Speed uses the
 * real elapsed time, and a failed read reports nothing: the next good one
 * covers the gap.
 */
internal class StatsPoller(private val spec: StatsSpec, private val onTraffic: (Traffic) -> Unit) {
    private val executor = Executors.newSingleThreadScheduledExecutor { Thread(it, "v2ray-box-stats") }
    private var last = Sample(0, 0)
    private var lastTime = System.nanoTime()

    init {
        // Fixed delay, so a slow read never overlaps with the next one.
        executor.scheduleWithFixedDelay(::poll, 1, 1, TimeUnit.SECONDS)
    }

    fun stop() {
        executor.shutdownNow()
    }

    private fun poll() {
        val sample = try {
            if (spec.clash) readClash() else readXray()
        } catch (e: IOException) {
            return logSkipped(e)
        } catch (e: IllegalStateException) { // JsonReader: unexpected shape
            return logSkipped(e)
        }
        if (executor.isShutdown) return
        val now = System.nanoTime()
        val seconds = (now - lastTime) / 1e9
        // Counters start over when the core does.
        val up = (sample.upTotal - last.upTotal).coerceAtLeast(0)
        val down = (sample.downTotal - last.downTotal).coerceAtLeast(0)
        last = sample
        lastTime = now
        if (Log.isLoggable(TAG, Log.VERBOSE)) Log.v(TAG, "Stats poll: up=$up down=$down in $seconds s")
        onTraffic(Traffic(sample, up, down, (up / seconds).toLong(), (down / seconds).toLong()))
    }

    private fun logSkipped(e: Exception) {
        if (!executor.isShutdown) Log.i(TAG, "Stats poll skipped: ${e.reason()}")
    }

    private fun readClash(): Sample = LocalHttp.request(spec, "GET", "/connections") { body ->
        var up = 0L
        var down = 0L
        var connections = 0L
        JsonReader(body).forEachKey { key ->
            when (key) {
                "uploadTotal" -> up = nextLong()
                "downloadTotal" -> down = nextLong()
                "connections" -> {
                    beginArray()
                    while (hasNext()) {
                        skipValue()
                        connections++
                    }
                    endArray()
                }
                else -> skipValue()
            }
        }
        Sample(up, down, connections)
    }

    /** `{"stats": {"outbound": {"<tag>": {"uplink": n, "downlink": n}}}}`; a tag appears with its first traffic. */
    private fun readXray(): Sample = LocalHttp.request(spec, "GET", "/debug/vars") { body ->
        var up = 0L
        var down = 0L
        JsonReader(body).forEachKey { root ->
            if (root != "stats") return@forEachKey skipValue()
            forEachKey { group ->
                if (group != "outbound") return@forEachKey skipValue()
                forEachKey { tag ->
                    if (tag !in spec.outboundTags) return@forEachKey skipValue()
                    forEachKey { direction ->
                        when (direction) {
                            "uplink" -> up += nextLong()
                            "downlink" -> down += nextLong()
                            else -> skipValue()
                        }
                    }
                }
            }
        }
        Sample(up, down)
    }

    private fun JsonReader.forEachKey(block: JsonReader.(String) -> Unit) {
        beginObject()
        while (hasNext()) block(nextName())
        endObject()
    }
}
