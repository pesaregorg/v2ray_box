package io.github.pesaregorg.v2ray_box.core

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.IBinder
import android.os.ParcelFileDescriptor
import android.os.RemoteException
import android.util.Log
import io.github.pesaregorg.v2ray_box.Code
import io.github.pesaregorg.v2ray_box.CoreException
import io.github.pesaregorg.v2ray_box.Engine
import io.github.pesaregorg.v2ray_box.TAG
import io.github.pesaregorg.v2ray_box.data.VpnState
import io.github.pesaregorg.v2ray_box.reason
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.TimeUnit

/**
 * The single slot for a second core instance, independent of the connection.
 * Calls block; none may come from the main thread.
 */
internal class AuxCore(private val context: Context) {
    private var handle = 0
    private var singbox: SingboxProcess? = null
    private var xray: XrayBinding? = null
    private val timeout = Runnable {
        Log.w(TAG, "Auxiliary core was not stopped in time")
        Thread(::stop).start()
    }

    @Synchronized
    fun start(engine: Engine, config: String): Int {
        if (singbox != null || xray != null) {
            throw CoreException(Code.BUSY, "An auxiliary core is already running")
        }
        try {
            if (engine == Engine.xray) {
                xray = XrayBinding().also { it.run(config) }
            } else {
                singbox = SingboxProcess.start(context, config).also { it.awaitPort(firstPort(config)) }
            }
        } catch (e: Exception) {
            stop()
            throw e
        }
        VpnState.main.postDelayed(timeout, MAX_LIFETIME_MS)
        return ++handle
    }

    @Synchronized
    fun stop(handle: Int) {
        if (handle == this.handle) stop()
    }

    @Synchronized
    fun stop() {
        VpnState.main.removeCallbacks(timeout)
        singbox?.stop()
        singbox = null
        xray?.close()
        xray = null
    }

    /**
     * Xray configs are checked in the auxiliary process too, because libXray
     * refuses to check one while an instance runs in the same process.
     */
    @Synchronized
    fun validate(engine: Engine, config: String): String {
        if (engine == Engine.singbox) return SingboxProcess.check(context, config)
        if (xray != null) throw CoreException(Code.BUSY, "An auxiliary core is running")
        val binding = XrayBinding()
        return try {
            binding.test(config)
            ""
        } catch (e: CoreException) {
            if (e.code == Code.INVALID_CONFIG) e.reason() else throw e
        } finally {
            binding.close()
        }
    }

    private fun firstPort(config: String): Int = try {
        JSONObject(config).optJSONArray("inbounds")?.optJSONObject(0)?.optInt("listen_port") ?: 0
    } catch (_: JSONException) {
        0
    }

    private inner class XrayBinding : ServiceConnection {
        private val connected = ArrayBlockingQueue<IBinder>(1)
        private val remote: IAuxXray

        init {
            val intent = Intent(context, AuxXrayService::class.java)
            context.bindService(intent, this, Context.BIND_AUTO_CREATE)
            val binder = connected.poll(10, TimeUnit.SECONDS)
            if (binder == null) {
                context.unbindService(this)
                throw CoreException(Code.START_FAILED, "The auxiliary process did not start")
            }
            remote = IAuxXray.Stub.asInterface(binder)
        }

        fun run(config: String) = call(config, remote::run)

        fun test(config: String) = call(config, remote::test)

        fun close() {
            // Unbinding stops the instance as well; stopping first frees its
            // ports before this call returns.
            try {
                remote.stop()
            } catch (_: RemoteException) {
                // The process is gone, and the instance with it.
            }
            context.unbindService(this)
        }

        private fun call(config: String, method: (ParcelFileDescriptor) -> String?) {
            val (read, write) = ParcelFileDescriptor.createPipe()
            Thread({
                try {
                    ParcelFileDescriptor.AutoCloseOutputStream(write).use { it.write(config.toByteArray()) }
                } catch (e: IOException) {
                    Log.w(TAG, "Auxiliary config: ${e.reason()}")
                }
            }, "xray-aux-config").start()
            val error = try {
                read.use(method)
            } catch (_: RemoteException) {
                throw CoreException(Code.START_FAILED, "The auxiliary process crashed")
            } ?: return
            throw CoreException(error.substringBefore('\n'), error.substringAfter('\n'))
        }

        override fun onServiceConnected(name: ComponentName, binder: IBinder) {
            connected.offer(binder)
        }

        override fun onServiceDisconnected(name: ComponentName) {}
    }

    private companion object {
        const val MAX_LIFETIME_MS = 120_000L
    }
}
