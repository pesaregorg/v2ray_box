package io.github.pesaregorg.v2ray_box.data

import android.content.Context
import android.os.Environment
import android.os.SystemClock
import android.util.AtomicFile
import android.util.Log
import io.github.pesaregorg.v2ray_box.StartRequest
import io.github.pesaregorg.v2ray_box.TAG
import io.github.pesaregorg.v2ray_box.reason
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException

/**
 * Everything the plugin persists: app-private JSON files that Android never
 * includes in a backup. Only used from the app's main process.
 */
internal class Storage private constructor(context: Context) {
    val dataDir = File(context.noBackupFilesDir, "v2ray_box")
    val singboxDir = File(dataDir, "singbox").apply { mkdirs() }

    private val stateDir = File(dataDir, "state").apply { mkdirs() }
    private val settings = JsonFile(File(stateDir, "settings.json"))
    private val request = JsonFile(File(stateDir, "request.json"))
    private val setupFile = JsonFile(File(stateDir, "setup.json"))
    private val trafficFile = JsonFile(File(stateDir, "traffic.json"))

    @Volatile
    private var trafficSaved = 0L

    fun readSetting(key: String): String? = settings.read { if (has(key)) getString(key) else null }

    fun writeSetting(key: String, value: String?) = settings.write { put(key, value) }

    /** The last accepted request, or null when there is none or it cannot be read. */
    val lastRequest: StartRequest?
        get() = request.read {
            try {
                if (length() == 0) null else StartRequest(this)
            } catch (e: JSONException) {
                Log.w(TAG, "Stored request is unusable: ${e.reason()}")
                null
            }
        }

    fun saveRequest(value: StartRequest) = request.replace(value.json)

    /** The last `PlatformSetup`. */
    var setup: JSONObject
        get() = setupFile.read { this }
        set(value) = setupFile.replace(value)

    fun totalTraffic(): Map<String, Long> =
        trafficFile.read { mapOf("upload" to optLong("upload"), "download" to optLong("download")) }

    /** Counted in memory at once, written to disk every [TRAFFIC_SAVE_MS]. */
    fun addTraffic(upload: Long, download: Long) {
        trafficFile.edit {
            put("upload", optLong("upload") + upload)
            put("download", optLong("download") + download)
        }
        val now = SystemClock.elapsedRealtime()
        if (now - trafficSaved < TRAFFIC_SAVE_MS) return
        trafficSaved = now
        trafficFile.save()
    }

    /** To be called when a connection ends. */
    fun flushTraffic() = trafficFile.save()

    fun resetTraffic() = trafficFile.replace(JSONObject())

    companion object {
        private const val TRAFFIC_SAVE_MS = 10_000

        @Volatile
        private var instance: Storage? = null

        fun of(context: Context): Storage = instance ?: synchronized(this) {
            instance ?: Storage(context.applicationContext).also { instance = it }
        }

        /**
         * Version 1.x wrote configs with credentials to external storage
         * (issue #7). The path is built by hand because `getExternalFilesDir`
         * would create the directory.
         */
        fun deleteLegacyFiles(context: Context) {
            @Suppress("DEPRECATION")
            val external = File(
                Environment.getExternalStorageDirectory(),
                "Android/data/${context.packageName}/files",
            )
            external.listFiles { file ->
                file.name == "active_config.json" ||
                    file.name == "singbox_config.json" ||
                    file.name.startsWith("ping_") && file.name.endsWith(".json")
            }?.forEach { Log.i(TAG, "Deleted 1.x file ${it.name}: ${it.delete()}") }
        }
    }
}

/** A JSON object cached in memory and replaced atomically on disk. */
private class JsonFile(file: File) {
    private val file = AtomicFile(file)
    private var json = try {
        JSONObject(String(this.file.readFully()))
    } catch (_: IOException) {
        JSONObject()
    } catch (e: JSONException) {
        Log.w(TAG, "${file.name} is damaged and was reset: ${e.reason()}")
        JSONObject()
    }

    @Synchronized
    fun <T> read(block: JSONObject.() -> T): T = json.block()

    /** Changes the value in memory only, until [save]. */
    @Synchronized
    fun edit(block: JSONObject.() -> Unit) = json.block()

    @Synchronized
    fun write(block: JSONObject.() -> Unit) {
        json.block()
        save()
    }

    @Synchronized
    fun replace(value: JSONObject) {
        json = value
        save()
    }

    @Synchronized
    fun save() {
        val stream = file.startWrite()
        try {
            stream.write(json.toString().toByteArray())
            file.finishWrite(stream)
        } catch (e: IOException) {
            file.failWrite(stream)
            throw e
        }
    }
}
