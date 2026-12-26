package io.github.pesaregorg.v2ray_box.service

import android.content.Context
import android.content.Intent
import android.net.Network
import android.net.VpnService
import android.os.ParcelFileDescriptor
import android.util.Log
import androidx.core.content.ContextCompat
import io.github.pesaregorg.v2ray_box.Code
import io.github.pesaregorg.v2ray_box.CoreException
import io.github.pesaregorg.v2ray_box.Engine
import io.github.pesaregorg.v2ray_box.StartRequest
import io.github.pesaregorg.v2ray_box.Status
import io.github.pesaregorg.v2ray_box.TAG
import io.github.pesaregorg.v2ray_box.core.SingboxProcess
import io.github.pesaregorg.v2ray_box.core.XrayCore
import io.github.pesaregorg.v2ray_box.data.Logs
import io.github.pesaregorg.v2ray_box.data.Storage
import io.github.pesaregorg.v2ray_box.data.VpnState
import io.github.pesaregorg.v2ray_box.reason
import org.json.JSONException
import java.io.IOException
import java.util.concurrent.Executors

/**
 * Runs a connection in the foreground, in VPN and in proxy mode alike: a
 * `VpnService` that creates no tunnel is an ordinary service.
 *
 * Status, [generation], [stats] and [network] belong to the main thread; the
 * cores and [tun] belong to [worker], which runs one start or stop at a time.
 */
internal class V2rayBoxService : VpnService() {
    private lateinit var notification: ServiceNotification
    private var stats: StatsPoller? = null
    private var network: NetworkMonitor? = null
    private var lastStartId = 0

    /** Changes with every start and stop, which makes the work before it obsolete. */
    @Volatile
    private var generation = 0

    private var tun: ParcelFileDescriptor? = null

    @Volatile // onSingboxExit compares it on the main thread.
    private var singbox: SingboxProcess? = null

    override fun onCreate() {
        super.onCreate()
        notification = ServiceNotification(this)
        instance = this
    }

    /** Always-on VPN starts the service with the system's own action and no request. */
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStartId = startId
        if (intent?.action == ACTION_STOP) {
            if (VpnState.status == Status.stopped) stopSelf(startId) else stop()
            return START_NOT_STICKY
        }
        val alwaysOn = intent?.action == SERVICE_INTERFACE
        val request = Storage.of(this).lastRequest
        try {
            notification.show(request?.name.orEmpty(), vpn = request?.vpn ?: true)
        } catch (e: RuntimeException) { // Not allowed in the background, or a missing type permission.
            fail(CoreException(Code.START_FAILED, "Foreground service refused: ${e.reason()}"))
            return START_NOT_STICKY
        }
        when {
            stopRequested && !alwaysOn -> shutdown()
            request == null ->
                fail(CoreException(Code.START_FAILED, "There is no previous connection to start"))
            alwaysOn && !request.vpn ->
                fail(CoreException(Code.START_FAILED, "Always-on VPN needs a connection in VPN mode; the last one was proxy only"))
            else -> start(request)
        }
        return START_NOT_STICKY
    }

    private fun start(request: StartRequest) {
        val id = ++generation
        stopObservers()
        VpnState.setStatus(Status.starting)
        worker.execute {
            try {
                // The old tunnel stays up until the new one replaces it, so
                // nothing leaks while a connection is being replaced.
                stopCores(keepTunnel = request.vpn)
                launch(request) { id != generation }
                VpnState.main.post { if (id == generation) onStarted(request) }
            } catch (e: Exception) {
                VpnState.main.post { if (id == generation) fail(e) }
            }
        }
    }

    private fun launch(request: StartRequest, cancelled: () -> Boolean) {
        Logs.add("Starting ${request.engine} (${if (request.vpn) "vpn" else "proxy"})")
        if (request.engine == Engine.singbox) {
            val process = SingboxProcess.start(this, request.config, Logs::add, ::onSingboxExit)
            singbox = process
            process.awaitPort(request.localPort, cancelled)
        }
        if (cancelled()) return
        if (request.vpn) {
            val previous = tun
            tun = Tunnel.establish(this, request)
            previous?.close()
            XrayCore.protector = ::protect
        }
        request.xrayConfig?.let { XrayCore.run(this, it, tun?.fd) }
    }

    private fun onStarted(request: StartRequest) {
        VpnState.setStatus(Status.started)
        notification.connected()
        network = NetworkMonitor(this) { onNetworkChanged(request, it) }
        stats = request.stats?.let { spec -> StatsPoller(spec, ::onTraffic) }
    }

    /** Runs on the poller's thread. */
    private fun onTraffic(traffic: Traffic) {
        if (traffic.upDelta > 0 || traffic.downDelta > 0) {
            Storage.of(this).addTraffic(traffic.upDelta, traffic.downDelta)
        }
        VpnState.main.post {
            if (VpnState.status != Status.started) return@post
            notification.speed(traffic.upSpeed, traffic.downSpeed)
            VpnState.emitStats(
                buildMap {
                    put("uplink", traffic.upSpeed)
                    put("downlink", traffic.downSpeed)
                    put("uplink-total", traffic.sample.upTotal)
                    put("downlink-total", traffic.sample.downTotal)
                    traffic.sample.connections?.let { put("connections-in", it) }
                },
            )
        }
    }

    private fun onNetworkChanged(request: StartRequest, network: Network) {
        val id = generation
        worker.execute {
            if (id != generation) return@execute
            Log.i(TAG, "Default network changed to $network")
            if (request.engine == Engine.xray) {
                XrayCore.onNetworkChanged(this, network)
            } else if (request.stats != null) {
                try {
                    // Closes every connection and resets the network state of sing-box.
                    LocalHttp.request(request.stats, "DELETE", "/connections") {}
                } catch (e: IOException) {
                    Log.w(TAG, "sing-box network reset: ${e.reason()}")
                }
            }
        }
    }

    private fun onSingboxExit(process: SingboxProcess) {
        VpnState.main.post {
            // While starting, launch() notices the exit itself.
            if (process !== singbox || VpnState.status != Status.started) return@post
            fail(CoreException(Code.CORE_CRASHED, process.failure))
        }
    }

    /** Reports [error] and ends the service. */
    private fun fail(error: Exception) {
        when (error) {
            is CoreException -> VpnState.alert(error.code, error.message)
            is JSONException -> VpnState.alert(Code.INVALID_CONFIG, error.reason())
            else -> {
                Log.e(TAG, "Start failed", error)
                VpnState.alert(Code.START_FAILED, error.reason())
            }
        }
        shutdown()
    }

    private fun shutdown() {
        val id = ++generation
        stopObservers()
        worker.execute {
            stopCores()
            VpnState.main.post {
                if (id != generation) return@post
                notification.hide()
                VpnState.setStatus(Status.stopped)
                // Keeps the service when another start is already on its way.
                stopSelf(lastStartId)
            }
        }
    }

    private fun stopObservers() {
        stats?.stop()
        stats = null
        network?.stop()
        network = null
    }

    private fun stopCores(keepTunnel: Boolean = false) {
        Storage.of(this).flushTraffic()
        XrayCore.stop()
        singbox?.stop()
        singbox = null
        if (keepTunnel) return
        XrayCore.protector = null
        // Xray used a duplicate of this descriptor; the tunnel ends when both are closed.
        tun?.close()
        tun = null
    }

    /** Another VPN app took over, or the user revoked the permission. */
    override fun onRevoke() {
        VpnState.main.post { fail(CoreException(Code.REVOKED, "The VPN was revoked by the system or another app")) }
    }

    override fun onDestroy() {
        instance = null
        // Normally everything is stopped by now; the system may also end the service.
        if (VpnState.status != Status.stopped) {
            ++generation
            stopObservers()
            worker.execute { stopCores() }
            VpnState.setStatus(Status.stopped)
        }
        super.onDestroy()
    }

    companion object {
        const val ACTION_STOP = "io.github.pesaregorg.v2ray_box.STOP"

        /** Shared by successive service instances, so that a start waits for the previous stop. */
        private val worker = Executors.newSingleThreadExecutor { Thread(it, "v2ray-box-worker") }

        private var instance: V2rayBoxService? = null

        /** A stop that came after the last start, maybe before Android delivered that start. */
        private var stopRequested = false

        /**
         * Starts the stored request. Main thread only. Throws when Android
         * refuses to start a service from the background.
         */
        fun start(context: Context) {
            ContextCompat.startForegroundService(context, Intent(context, V2rayBoxService::class.java))
            stopRequested = false
            VpnState.setStatus(Status.starting)
        }

        /** Main thread only. */
        fun stop() {
            stopRequested = true
            if (VpnState.status == Status.stopped) return
            VpnState.setStatus(Status.stopping)
            instance?.shutdown()
        }
    }
}
