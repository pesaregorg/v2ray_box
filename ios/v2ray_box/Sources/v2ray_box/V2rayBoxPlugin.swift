import Flutter
import Foundation

/// The iOS side of `V2rayBoxPlatform`. Wire format: doc/dev/CONTRACT.md,
/// section 4.
public final class V2rayBoxPlugin: NSObject, FlutterPlugin {
    /// Set it before the plugins are registered; see `V2rayBoxAuxCore`.
    public static var auxCore: V2rayBoxAuxCore?

    private let status = EventStream()
    private let stats = EventStream()
    private let alerts = EventStream()
    private let logs = EventStream()
    private let aux = V2rayBoxPlugin.auxCore.map(AuxSlot.init)
    private let tunnel: TunnelController

    public static func register(with registrar: FlutterPluginRegistrar) {
        // Flutter registers plugins on the main thread.
        let plugin = MainActor.assumeIsolated { V2rayBoxPlugin() }
        let messenger = registrar.messenger()
        registrar.addMethodCallDelegate(plugin, channel: FlutterMethodChannel(name: "v2ray_box", binaryMessenger: messenger))
        for (name, stream) in [
            "status": plugin.status, "stats": plugin.stats, "alerts": plugin.alerts, "logs": plugin.logs,
        ] {
            FlutterEventChannel(name: "v2ray_box/\(name)", binaryMessenger: messenger).setStreamHandler(stream)
        }
        registrar.publish(plugin)
    }

    @MainActor
    override init() {
        tunnel = TunnelController()
        super.init()
        tunnel.onStatus = { [status] in status.send(["status": $0.rawValue]) }
        tunnel.onStats = { [stats] in stats.send($0) }
        tunnel.onAlert = { [alerts] in alerts.send(["type": $0.type, "message": $0.message]) }
        tunnel.onLogs = { [logs] in $0.forEach { logs.send(["message": $0]) } }
        tunnel.isObserved = { [stats, logs] in stats.isListening || logs.isListening }
        status.onListen = { [tunnel, status] in
            MainActor.assumeIsolated { status.send(["status": tunnel.status.rawValue]) }
        }
        // An alert can precede the first listener: a failed on-demand start is
        // reported by `setup`.
        alerts.keepsUndelivered = true
    }

    public func detachFromEngine(for _: FlutterPluginRegistrar) {
        aux?.stop(nil) {}
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let arguments = call.arguments as? [String: Any] ?? [:]
        Task { @MainActor in
            do {
                result(try await self.handle(call.method, arguments))
            } catch let error as PluginError {
                result(FlutterError(code: error.code, message: error.message, details: nil))
            } catch {
                result(FlutterError(code: "start_failed", message: error.localizedDescription, details: nil))
            }
        }
    }

    @MainActor
    private func handle(_ method: String, _ arguments: [String: Any]) async throws -> Any? {
        switch method {
        case "setup":
            await tunnel.setup(arguments["ios"] as? [String: Any] ?? [:])
        case "start":
            try await tunnel.start(arguments)
        case "stop":
            try await tunnel.stop()
        case "get_status":
            return tunnel.status.rawValue
        case "get_session":
            return try tunnel.store().loadRequest()?.session
        case "check_vpn_permission":
            return await tunnel.hasPermission()
        case "request_vpn_permission":
            return try await tunnel.requestPermission()
        case "start_aux":
            let (slot, config) = try auxRequest(arguments)
            return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int, Error>) in
                slot.start(config) { continuation.resume(with: $0.mapError { $0 }) }
            }
        case "stop_aux":
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                guard let aux else { return continuation.resume() }
                aux.stop(arguments["handle"] as? Int ?? 0) { continuation.resume() }
            }
        case "validate_config":
            let (slot, config) = try auxRequest(arguments)
            return await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
                slot.validate(config) { continuation.resume(returning: $0) }
            }
        case "get_core_info":
            return coreInfo()
        case "get_data_dir":
            return try tunnel.store().dataDirectory.path
        case "get_total_traffic":
            let total = try tunnel.store().totalTraffic
            return ["upload": total.upload, "download": total.download]
        case "reset_total_traffic":
            try tunnel.store().resetTraffic()
        case "get_logs":
            return await tunnel.logs()
        case "clear_logs":
            await tunnel.clearLogs()
            logs.send(["cleared": true])
        case "get_installed_packages":
            return [Any]()
        case "get_package_icon":
            return nil
        case "read_setting":
            return try tunnel.store()[setting: key(arguments)]
        case "write_setting":
            try tunnel.store()[setting: key(arguments)] = arguments["value"] as? String
        default:
            return FlutterMethodNotImplemented
        }
        return nil
    }

    private func key(_ arguments: [String: Any]) throws -> String {
        guard let key = arguments["key"] as? String else { throw PluginError("invalid_config", "Missing 'key'") }
        return key
    }

    private func auxRequest(_ arguments: [String: Any]) throws -> (AuxSlot, String) {
        guard arguments["engine"] as? String == TunnelEngine.singbox.rawValue else {
            throw PluginError("unsupported", "On iOS only sing-box can run inside the app")
        }
        guard let aux else {
            throw PluginError("unsupported", "Libbox is not linked into the app target; see LibboxAuxCore.swift")
        }
        guard let config = arguments["config"] as? String else { throw PluginError("invalid_config", "Missing 'config'") }
        return (aux, config)
    }

    @MainActor
    private func coreInfo() -> [String: Any] {
        let tunnels = tunnel.options.tunnels
        let store = try? tunnel.store()
        func core(_ engine: TunnelEngine, version: String?) -> [String: Any] {
            [
                "available": tunnels[engine] != nil,
                "version": version ?? store?[coreVersion: engine] ?? NSNull(),
            ]
        }
        var capabilities = tunnels.isEmpty ? [] : ["vpn", "proxy"]
        if aux != nil { capabilities.append("aux_singbox") }
        return [
            "xray": core(.xray, version: nil),
            "singbox": core(.singbox, version: aux?.core.version),
            "capabilities": capabilities,
        ]
    }
}

/// One event channel. Main thread only.
final class EventStream: NSObject, FlutterStreamHandler {
    var onListen: () -> Void = {}
    var keepsUndelivered = false
    private var sink: FlutterEventSink?
    private var undelivered: [Any] = []

    var isListening: Bool { sink != nil }

    func send(_ event: Any) {
        if let sink {
            sink(event)
        } else if keepsUndelivered {
            undelivered = undelivered.suffix(9) + [event]
        }
    }

    func onListen(withArguments _: Any?, eventSink: @escaping FlutterEventSink) -> FlutterError? {
        sink = eventSink
        onListen()
        undelivered.forEach(eventSink)
        undelivered.removeAll()
        return nil
    }

    func onCancel(withArguments _: Any?) -> FlutterError? {
        sink = nil
        return nil
    }
}
