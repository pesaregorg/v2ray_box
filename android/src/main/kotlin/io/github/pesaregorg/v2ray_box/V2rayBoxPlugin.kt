package io.github.pesaregorg.v2ray_box

import android.content.Context
import android.net.VpnService
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.github.pesaregorg.v2ray_box.core.AuxCore
import io.github.pesaregorg.v2ray_box.core.SingboxProcess
import io.github.pesaregorg.v2ray_box.core.XrayCore
import io.github.pesaregorg.v2ray_box.data.Logs
import io.github.pesaregorg.v2ray_box.data.StateListener
import io.github.pesaregorg.v2ray_box.data.Storage
import io.github.pesaregorg.v2ray_box.data.VpnState
import io.github.pesaregorg.v2ray_box.service.V2rayBoxService
import io.github.pesaregorg.v2ray_box.service.applyAndroidOptions
import org.json.JSONException
import org.json.JSONObject
import java.util.concurrent.ExecutionException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.FutureTask

/**
 * The method and event channels of `doc/dev/CONTRACT.md`, section 4. The
 * connection lives in [V2rayBoxService] and outlives this object.
 */
class V2rayBoxPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {
    private lateinit var context: Context
    private lateinit var storage: Storage
    private lateinit var aux: AuxCore
    private lateinit var methods: MethodChannel
    private lateinit var events: List<EventChannel>
    private lateinit var io: ExecutorService
    private val permissions = Permissions()
    private var activityBinding: ActivityPluginBinding? = null

    private val sinks = mutableMapOf<String, EventChannel.EventSink>()
    private val forwarder = object : StateListener {
        override fun onStatus(status: Status) = send(STATUS, mapOf("status" to status.name))
        override fun onStats(stats: Map<String, Long>) = send(STATS, stats)
        override fun onAlert(type: String, message: String?) = send(ALERTS, mapOf("type" to type, "message" to message))
        override fun onLog(line: String) = send(LOGS, mapOf("message" to line))
        override fun onLogsCleared() = send(LOGS, mapOf("cleared" to true))

        private fun send(channel: String, event: Any) {
            sinks[channel]?.success(event)
        }
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        storage = Storage.of(context)
        aux = AuxCore(context)
        io = Executors.newCachedThreadPool()
        methods = MethodChannel(binding.binaryMessenger, "v2ray_box").also { it.setMethodCallHandler(this) }
        events = listOf(STATUS, STATS, ALERTS, LOGS).map { name ->
            EventChannel(binding.binaryMessenger, "v2ray_box/$name").also { it.setStreamHandler(SinkHolder(name)) }
        }
        VpnState.listeners += forwarder
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        VpnState.listeners -= forwarder
        methods.setMethodCallHandler(null)
        events.forEach { it.setStreamHandler(null) }
        sinks.clear()
        io.execute(aux::stop)
        io.shutdown()
    }

    private inner class SinkHolder(private val name: String) : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
            sinks[name] = sink
            if (name == STATUS) forwarder.onStatus(VpnState.status)
        }

        override fun onCancel(arguments: Any?) {
            sinks -= name
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setup" -> background(result) { setup(JSONObject(call.arguments<Map<String, Any?>>()!!)) }
            "start" -> start(call, result)
            "stop" -> answer(result) { V2rayBoxService.stop() }
            "get_status" -> result.success(VpnState.status.name)
            "get_session" -> background(result) { storage.lastRequest?.session }
            "check_vpn_permission" -> answer(result) { VpnService.prepare(context) == null }
            "request_vpn_permission" -> permissions.requestVpn(context, result::success)
            "start_aux" -> background(result) { aux.start(call.engine(), call.config()) }
            "stop_aux" -> background(result) { aux.stop(call.argument<Number>("handle")!!.toInt()) }
            "validate_config" -> background(result) { aux.validate(call.engine(), call.config()) }
            "get_core_info" -> background(result, ::coreInfo)
            "get_data_dir" -> result.success(storage.dataDir.path)
            "get_total_traffic" -> background(result, storage::totalTraffic)
            "reset_total_traffic" -> background(result, storage::resetTraffic)
            "get_logs" -> result.success(Logs.snapshot())
            "clear_logs" -> answer(result, Logs::clear)
            "get_installed_packages" -> background(result) { InstalledApps.list(context) }
            "get_package_icon" -> background(result) { InstalledApps.icon(context, call.argument("packageName")!!) }
            "read_setting" -> background(result) { storage.readSetting(call.argument("key")!!) }
            "write_setting" -> background(result) {
                storage.writeSetting(call.argument("key")!!, call.argument("value"))
            }
            else -> result.notImplemented()
        }
    }

    private fun setup(options: JSONObject) {
        storage.setup = options
        Storage.deleteLegacyFiles(context)
        applyAndroidOptions(context, options.optJSONObject("android"))
    }

    /** Refuses what is known to fail now; later failures arrive as alerts. */
    private fun start(call: MethodCall, result: MethodChannel.Result) = background(result) {
        val request = StartRequest(JSONObject(call.arguments<Map<String, Any?>>()!!))
        if (request.engine == Engine.singbox && SingboxProcess.binary(context) == null) {
            throw CoreException(Code.CORE_MISSING, "sing-box (libsingbox.so) is not bundled with this app for this device")
        }
        if (request.xrayConfig != null && !XrayCore.available) {
            throw CoreException(
                Code.CORE_MISSING,
                if (request.engine == Engine.xray) {
                    "Xray-core (libxray.aar) is not bundled with this app"
                } else {
                    "sing-box needs libxray.aar as well in VPN mode; without it only proxy mode works"
                },
            )
        }
        if (request.vpn && VpnService.prepare(context) != null) {
            throw CoreException(Code.PERMISSION_DENIED, "The VPN permission has not been granted")
        }
        storage.saveRequest(request)
        onMain {
            val options = storage.setup.optJSONObject("android")
            if (options?.optBoolean("askNotificationPermission", true) != false) permissions.askForNotifications()
            V2rayBoxService.start(context)
        }
    }

    private fun coreInfo(): Map<String, Any> {
        val xray = XrayCore.available
        val singbox = SingboxProcess.binary(context) != null
        return mapOf(
            "xray" to mapOf("available" to xray, "version" to XrayCore.version),
            "singbox" to mapOf("available" to singbox, "version" to SingboxProcess.version(context)),
            "capabilities" to buildList {
                if (xray) addAll(listOf("vpn", "per_app", "aux_xray"))
                if (xray || singbox) add("proxy")
                if (singbox) add("aux_singbox")
            },
        )
    }

    private fun MethodCall.engine() = Engine.valueOf(argument<String>("engine")!!)

    private fun MethodCall.config() = argument<String>("config")!!

    /** Runs [block] off the main thread. */
    private fun background(result: MethodChannel.Result, block: () -> Any?) = io.execute {
        val reply = capture(result, block)
        VpnState.main.post(reply)
    }

    private fun onMain(block: () -> Unit) {
        val task = FutureTask(block)
        VpnState.main.post(task)
        try {
            task.get()
        } catch (e: ExecutionException) {
            throw e.cause ?: e
        }
    }

    private fun answer(result: MethodChannel.Result, block: () -> Any?) = capture(result, block).run()

    private fun capture(result: MethodChannel.Result, block: () -> Any?): Runnable = try {
        val value = block()
        Runnable { result.success(value.takeIf { it != Unit }) }
    } catch (e: Exception) {
        val code = when (e) {
            is CoreException -> e.code
            is JSONException -> Code.INVALID_CONFIG
            else -> Code.START_FAILED.also { Log.e(TAG, "Unexpected failure", e) }
        }
        Runnable { result.error(code, e.reason(), null) }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        permissions.activity = binding.activity
        binding.addActivityResultListener(permissions)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeActivityResultListener(permissions)
        activityBinding = null
        permissions.activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        onDetachedFromActivityForConfigChanges()
        permissions.onDetached()
    }

    private companion object {
        const val STATUS = "status"
        const val STATS = "stats"
        const val ALERTS = "alerts"
        const val LOGS = "logs"
    }
}
