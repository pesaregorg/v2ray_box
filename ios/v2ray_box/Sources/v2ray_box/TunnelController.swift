import Foundation
import NetworkExtension

/// An error with one of Dart's `V2rayBoxErrorCode` values.
struct PluginError: Error {
    let code: String
    let message: String

    init(_ code: String, _ message: String) {
        self.code = code
        self.message = message
    }
}

/// Owns the VPN configuration of the app and mirrors the state of its tunnel.
@MainActor
final class TunnelController {
    enum Status: String {
        case stopped, starting, started, stopping
    }

    var onStatus: (Status) -> Void = { _ in }
    var onStats: ([String: Int64]) -> Void = { _ in }
    var onLogs: ([String]) -> Void = { _ in }
    var onAlert: (TunnelFailure) -> Void = { _ in }
    /// Whether anything listens to stats or logs; polling is pointless if not.
    var isObserved: () -> Bool = { false }

    private(set) var options = IosOptions()
    private(set) var status = Status.stopped
    private var manager: NETunnelProviderManager?
    private var cachedStore: TunnelStore?
    /// True from the moment `start` was accepted until iOS begins to connect;
    /// hides the stop of the connection that is being replaced.
    private var isStartPending = false
    private var isStopRequested = false
    private var pollTask: Task<Void, Never>?
    private var lastLog: Int64 = 0
    private var lastOperation: Task<Void, Never>?
    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshStatus() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        pollTask?.cancel()
    }

    func store() throws -> TunnelStore {
        if let cachedStore { return cachedStore }
        do {
            let store = try TunnelStore(appGroup: options.appGroup)
            cachedStore = store
            return store
        } catch {
            throw PluginError("start_failed", error.localizedDescription)
        }
    }

    func setup(_ map: [String: Any]) async {
        let options = IosOptions(map)
        if options.appGroup != self.options.appGroup { cachedStore = nil }
        self.options = options
        // A tunnel may be up from an earlier run of the app, and a start
        // without the app may have failed since.
        await loadManager()
        if status == .stopped { reportEnd(unexpected: false) }
    }

    // MARK: permission

    func hasPermission() async -> Bool {
        await loadManager()
        return manager != nil
    }

    func requestPermission() async throws -> Bool {
        if await hasPermission() { return true }
        guard let bundleId = options.tunnels.values.sorted().first else {
            throw PluginError("core_missing", "The app has no packet tunnel extension")
        }
        do {
            try await saveManager(providerBundleId: bundleId, request: nil)
            return true
        } catch let error as PluginError where error.code == "permission_denied" {
            return false
        }
    }

    // MARK: start and stop

    /// Runs `body` after every earlier start or stop has finished.
    private func serialized(_ body: @escaping @MainActor () async throws -> Void) async throws {
        let previous = lastOperation
        let task = Task { @MainActor in
            await previous?.value
            try await body()
        }
        lastOperation = Task { _ = try? await task.value }
        try await task.value
    }

    func start(_ arguments: [String: Any]) async throws {
        try await serialized { [self] in try await performStart(arguments) }
    }

    private func performStart(_ arguments: [String: Any]) async throws {
        guard let engine = (arguments["engine"] as? String).flatMap(TunnelEngine.init) else {
            throw PluginError("invalid_config", "Unknown engine")
        }
        guard let bundleId = options.tunnels[engine] else {
            throw PluginError(
                "core_missing",
                "The app has no packet tunnel extension for \(engine.rawValue): add one, with \(TunnelEngine.infoKey) in its "
                    + "Info.plist, or set its bundle identifier in IosOptions"
            )
        }
        let store = try store()
        isStopRequested = false
        isStartPending = true
        refreshStatus()
        do {
            await loadManager()
            try await stopRunningTunnel()
            let request: TunnelRequest
            do {
                request = try store.save(request: arguments)
            } catch {
                throw PluginError("invalid_config", "The start request could not be stored: \(error.localizedDescription)")
            }
            store.record(failure: nil)
            store.isRunning = false
            try await saveManager(providerBundleId: bundleId, request: request)
            do {
                try manager?.connection.startVPNTunnel()
            } catch {
                throw PluginError("start_failed", error.localizedDescription)
            }
            // The switch to `connecting` can lag behind; do not show the gap.
            for _ in 0 ..< 60 where manager?.connection.status.isActive == false {
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            isStartPending = false
            refreshStatus()
        } catch {
            isStartPending = false
            isStopRequested = true
            refreshStatus()
            throw error
        }
    }

    func stop() async throws {
        try await serialized { [self] in
            isStopRequested = true
            await loadManager()
            try await stopRunningTunnel()
        }
    }

    /// Returns once the tunnel is down.
    private func stopRunningTunnel() async throws {
        guard let manager else { return }
        // An on-demand rule would bring the tunnel straight back.
        if manager.isOnDemandEnabled {
            manager.isOnDemandEnabled = false
            try? await manager.saveToPreferences()
        }
        guard manager.connection.status.isActive else { return }
        manager.connection.stopVPNTunnel()
        for _ in 0 ..< 100 where manager.connection.status.isActive {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        if manager.connection.status.isActive {
            throw PluginError("start_failed", "The running connection did not stop")
        }
    }

    // MARK: VPN configuration

    private func loadManager() async {
        let managers = (try? await NETunnelProviderManager.loadAllFromPreferences()) ?? []
        // One configuration serves both engines; `start` points it at the
        // extension it needs.
        manager = managers.first(where: \.connection.status.isActive) ?? managers.first
        refreshStatus()
    }

    private func saveManager(providerBundleId: String, request: TunnelRequest?) async throws {
        let manager = manager ?? NETunnelProviderManager()
        let configuration = NETunnelProviderProtocol()
        configuration.providerBundleIdentifier = providerBundleId
        configuration.serverAddress = options.vpnDescription
        configuration.providerConfiguration = ["appGroup": options.appGroup]
        let isVpn = request?.isVpn == true
        if isVpn, options.killSwitch {
            configuration.includeAllNetworks = true
            configuration.excludeLocalNetworks = request?.tun?.bypassLan ?? true
        }
        manager.protocolConfiguration = configuration
        manager.localizedDescription = options.vpnDescription
        manager.isEnabled = true
        manager.onDemandRules = options.onDemand ? [NEOnDemandRuleConnect()] : []
        manager.isOnDemandEnabled = options.onDemand && isVpn
        do {
            try await manager.saveToPreferences()
            // Starting right after the first save fails until it is reloaded.
            try await manager.loadFromPreferences()
        } catch let error as NEVPNError where error.code == .configurationReadWriteFailed {
            throw PluginError("permission_denied", "The VPN configuration was not allowed: \(error.localizedDescription)")
        } catch {
            throw PluginError("start_failed", "The VPN configuration could not be saved: \(error.localizedDescription)")
        }
        self.manager = manager
    }

    // MARK: status

    private func refreshStatus() {
        let next = Self.status(for: manager?.connection.status ?? .invalid, isStartPending: isStartPending)
        guard next != status else { return }
        status = next
        onStatus(next)
        switch next {
        case .starting, .started:
            startPolling()
        case .stopping:
            pollTask?.cancel()
        case .stopped:
            pollTask?.cancel()
            // Not `!= .stopping`: a failed start passes through `disconnecting`.
            reportEnd(unexpected: !isStopRequested)
        }
    }

    nonisolated static func status(for status: NEVPNStatus, isStartPending: Bool) -> Status {
        if isStartPending { return .starting }
        switch status {
        case .connecting, .reasserting: return .starting
        case .connected: return .started
        case .disconnecting: return .stopping
        case .disconnected, .invalid: return .stopped
        @unknown default: return .stopped
        }
    }

    /// Delivers the remaining log lines and the reason a session ended.
    private func reportEnd(unexpected: Bool) {
        guard let store = try? store() else { return }
        if let logs = store.logs { deliver(logs) }
        let died = store.isRunning
        store.isRunning = false
        if let failure = store.takeFailure() {
            onAlert(failure)
        } else if died, !isStopRequested {
            // The extension had no chance to record a reason.
            onAlert(TunnelFailure(
                type: "core_crashed",
                message: "The tunnel extension ended unexpectedly (a crash, or the iOS memory limit)"
            ))
        } else if unexpected, #available(iOS 16.0, *) {
            // The extension could not record a reason: it never ran, or it has no
            // App Group. No error means the user stopped it in Settings.
            manager?.connection.fetchLastDisconnectError { [weak self] error in
                guard let error else { return }
                Task { @MainActor in self?.onAlert(.startFailed(error.localizedDescription)) }
            }
        }
    }

    // MARK: stats and logs

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            var meter = SpeedMeter()
            while !Task.isCancelled {
                let began = TunnelTraffic.now()
                // One poll at a time: the next one waits for this reply.
                if let self, self.isObserved() { await self.poll(&meter) }
                let rest = max(0.1, 1 - (TunnelTraffic.now() - began))
                try? await Task.sleep(nanoseconds: UInt64(rest * 1_000_000_000))
            }
        }
    }

    private func poll(_ meter: inout SpeedMeter) async {
        guard let reply = await send(TunnelMessage(command: .poll, after: lastLog)), !Task.isCancelled else { return }
        deliver(reply.logs)
        if status == .started, let traffic = reply.traffic, let payload = meter.payload(for: traffic) {
            onStats(payload)
        }
    }

    private func deliver(_ logs: TunnelLogs) {
        let lines = logs.after(lastLog).lines
        lastLog = max(lastLog, logs.last)
        if !lines.isEmpty { onLogs(lines) }
    }

    private func send(_ message: TunnelMessage) async -> TunnelReply? {
        guard
            let session = manager?.connection as? NETunnelProviderSession,
            session.status.isActive,
            let data = try? JSONEncoder().encode(message)
        else { return nil }
        let reply: Data? = await withCheckedContinuation { continuation in
            do {
                try session.sendProviderMessage(data) { continuation.resume(returning: $0) }
            } catch {
                continuation.resume(returning: nil)
            }
        }
        return reply.flatMap { try? JSONDecoder().decode(TunnelReply.self, from: $0) }
    }

    func logs() async -> [String] {
        if let reply = await send(TunnelMessage(command: .poll)) { return reply.logs.lines }
        return (try? store())?.logs?.lines ?? []
    }

    func clearLogs() async {
        _ = await send(TunnelMessage(command: .clearLogs))
        (try? store())?.logs = nil
    }
}

extension NEVPNStatus {
    /// A tunnel process exists or is about to.
    var isActive: Bool {
        switch self {
        case .connecting, .connected, .reasserting, .disconnecting: return true
        default: return false
        }
    }
}
