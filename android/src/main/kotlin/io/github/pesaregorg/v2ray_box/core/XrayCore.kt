package io.github.pesaregorg.v2ray_box.core

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.system.Os
import android.system.OsConstants
import android.util.Log
import io.github.pesaregorg.v2ray_box.Code
import io.github.pesaregorg.v2ray_box.CoreException
import io.github.pesaregorg.v2ray_box.TAG
import io.github.pesaregorg.v2ray_box.data.Logs
import io.github.pesaregorg.v2ray_box.reason
import org.json.JSONException
import org.json.JSONObject
import java.io.FileInputStream
import java.lang.reflect.InvocationTargetException
import java.lang.reflect.Method
import java.lang.reflect.Proxy
import java.net.Inet4Address

/**
 * Xray-core inside this process, through libXray's `Invoke` JSON API (v3).
 *
 * libxray.aar is added by the app and may be absent, and its surface is three
 * static methods, so it is bound by reflection instead of a build dependency.
 */
internal object XrayCore {
    private const val API_VERSION = 3
    private const val FALLBACK_DNS = "1.1.1.1"

    /** `VpnService.protect` while a tunnel is up, else null. */
    @Volatile
    var protector: ((Int) -> Boolean)? = null

    private class Binding(library: Class<*>) {
        private val controllerType = Class.forName("libXray.DialerController")
        private val controller = Proxy.newProxyInstance(
            controllerType.classLoader,
            arrayOf(controllerType),
        ) { self, method, args ->
            when (method.name) {
                // The app is excluded from its own tunnel, so a socket that
                // cannot be protected still works.
                "protectFd" -> true.also { protector?.invoke((args[0] as Long).toInt()) }
                "hashCode" -> System.identityHashCode(self)
                "equals" -> self === args[0]
                else -> "DialerController"
            }
        }
        val invoke: Method = library.getMethod("invoke", String::class.java)
        private val setDns = library.getMethod("setDNS", controllerType, String::class.java)

        init {
            library.getMethod("registerDialerController", controllerType).invoke(null, controller)
        }

        fun setDns(server: String) {
            setDns.invoke(null, controller, server)
        }
    }

    private val binding: Binding? by lazy {
        try {
            Binding(Class.forName("libXray.LibXray")).also { captureOutput() }
        } catch (_: ClassNotFoundException) {
            null
        } catch (e: ReflectiveOperationException) {
            null.also { Log.e(TAG, "libxray.aar does not match this plugin version", e) }
        } catch (e: LinkageError) {
            null.also { Log.e(TAG, "libxray.aar has no library for this device", e) }
        }
    }

    val available get() = binding != null

    val version: String? by lazy {
        if (!available) null else invoke("xrayVersion").optString("version")
    }

    /** Starts the instance of this process. [tunFd] is handed to the `tun` inbound. */
    fun run(context: Context, config: String, tunFd: Int? = null) {
        val prepared = if (tunFd == null) config else withTunFd(config, tunFd)
        setDns(context, null)
        val payload = JSONObject().put("xrayJson", prepared)
        try {
            invoke("runXray", payload)
        } catch (e: CoreException) {
            // libXray reports every failure alike. A config that does not even
            // build is invalid; otherwise starting it failed.
            if (e.code == Code.START_FAILED && test(config).isNotEmpty()) {
                throw CoreException(Code.INVALID_CONFIG, e.reason())
            }
            throw e
        }
    }

    /** Returns the core's complaint, or an empty string. Fails while an instance runs. */
    fun test(config: String): String = try {
        invoke("testXray", JSONObject().put("xrayJson", config))
        ""
    } catch (e: CoreException) {
        if (e.code == Code.CORE_MISSING) throw e
        e.reason()
    }

    fun stop() {
        if (!available) return
        try {
            invoke("stopXray")
        } catch (e: CoreException) {
            Log.w(TAG, "stopXray: ${e.reason()}")
        }
    }

    /** Drops connections that still use the previous network, so that they are dialed again. */
    fun onNetworkChanged(context: Context, network: Network) {
        setDns(context, network)
        try {
            invoke("resetConnections", JSONObject())
        } catch (e: CoreException) {
            // Needs env["libxray.conntrack"] = "true" in the config.
            Log.i(TAG, "resetConnections: ${e.reason()}")
        }
    }

    /**
     * Go has no system resolver on Android. Generated configs never need one;
     * hand-written ones may, so point Go at the network's own DNS server.
     */
    private fun setDns(context: Context, network: Network?) {
        val connectivity = context.getSystemService(ConnectivityManager::class.java)
        val servers = (network ?: connectivity.activeNetwork)
            ?.let(connectivity::getLinkProperties)?.dnsServers.orEmpty()
            .filterNot { it.isLinkLocalAddress }
        val server = (servers.firstOrNull { it is Inet4Address } ?: servers.firstOrNull())?.hostAddress
            ?: FALLBACK_DNS
        try {
            binding?.setDns(if (':' in server) "[$server]:53" else "$server:53")
        } catch (e: InvocationTargetException) {
            Log.w(TAG, "setDNS($server): ${e.targetException.reason()}")
        }
    }

    private fun withTunFd(config: String, fd: Int): String {
        val json = try {
            JSONObject(config)
        } catch (_: JSONException) {
            throw CoreException(Code.INVALID_CONFIG, "The Xray config is not a JSON object")
        }
        val env = json.optJSONObject("env") ?: JSONObject().also { json.put("env", it) }
        env.put("xray.tun.fd", fd.toString())
        return json.toString()
    }

    private fun invoke(method: String, payload: JSONObject? = null): JSONObject {
        val library = binding ?: throw CoreException(
            Code.CORE_MISSING,
            "Xray-core is not bundled with this app: add libxray.aar (scripts/android/build_android_libxray.sh)",
        )
        val request = JSONObject().put("apiVersion", API_VERSION).put("method", method)
        if (payload != null) request.put("payload", payload)
        val response = JSONObject(library.invoke.invoke(null, request.toString()) as String)
        if (!response.optBoolean("success")) {
            throw CoreException(Code.START_FAILED, response.optString("error"))
        }
        return response.optJSONObject("data") ?: JSONObject()
    }

    /**
     * Xray writes its log to stdout, which gomobile sends to logcat. Taking
     * over the descriptor after the library is loaded gives us the lines.
     */
    private fun captureOutput() {
        val (read, write) = Os.pipe()
        Os.dup2(write, OsConstants.STDOUT_FILENO)
        Os.close(write)
        Thread({
            FileInputStream(read).bufferedReader().forEachLine(Logs::add)
        }, "xray-log").apply { isDaemon = true }.start()
    }
}
