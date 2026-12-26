// Base class of the packet tunnel extensions. It owns the session (request,
// settings, logs, traffic, failures); the engine-specific file next to it runs
// the core.

import Foundation
import NetworkExtension

/// One proxy core. All calls come from the provider's serial queue.
protocol TunnelCore: AnyObject {
    var version: String { get }
    /// Blocks until the core runs. Throws `TunnelFailure` with the core's error.
    func start(_ request: TunnelRequest) throws
    func stop()
    /// Counters since `start`; nil when they could not be read.
    func traffic() -> TunnelTraffic?
}

/// What a core needs from the extension around it. A protocol because iOS
/// creates no `NEProvider` outside a signed extension, so tests bring their own.
protocol TunnelHost: AnyObject {
    var logs: TunnelLogBuffer { get }
    var store: TunnelStore! { get }
    /// True when the kill switch is on.
    var coversAllNetworks: Bool { get }
    /// Applies `settings` and waits. Never call it on the main queue.
    func apply(_ settings: NEPacketTunnelNetworkSettings) throws
    /// Ends the session because the core stopped on its own.
    func coreStopped(_ message: String)
}

class TunnelProvider: NEPacketTunnelProvider, TunnelHost {
    let logs = TunnelLogBuffer()
    private(set) var store: TunnelStore!

    private let queue = DispatchQueue(label: "v2ray_box.tunnel")
    private var core: TunnelCore?
    private var saveTimer: DispatchSourceTimer?
    private var savedTraffic: (uplink: Int64, downlink: Int64) = (0, 0)

    /// Overridden by the engine file.
    class var engine: TunnelEngine { fatalError("override engine") }
    func makeCore() throws -> TunnelCore { fatalError("override makeCore()") }

    // MARK: lifecycle

    override func startTunnel(options _: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        queue.async { [self] in
            do {
                try startSession()
                completionHandler(nil)
            } catch {
                let failure = error as? TunnelFailure ?? .startFailed(error.localizedDescription)
                endSession(failure: failure)
                completionHandler(failure)
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        queue.async { [self] in
            var failure: TunnelFailure?
            if reason == .superceded || reason == .configurationDisabled {
                failure = TunnelFailure(type: "revoked", message: "Another VPN configuration took over")
            }
            endSession(failure: failure)
            completionHandler()
        }
    }

    private func startSession() throws {
        let provider = protocolConfiguration as? NETunnelProviderProtocol
        store = try TunnelStore(appGroup: provider?.providerConfiguration?["appGroup"] as? String ?? "")
        store.record(failure: nil)
        guard let request = store.loadRequest() else {
            throw TunnelFailure.startFailed("There is no stored connection to start; connect from the app first")
        }
        guard request.engine == Self.engine.rawValue else {
            throw TunnelFailure.startFailed("This extension runs \(Self.engine.rawValue), not \(request.engine)")
        }
        store.isRunning = true
        savedTraffic = (0, 0)
        let core = try makeCore()
        self.core = core
        try core.start(request)
        store[coreVersion: Self.engine] = core.version

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 60, repeating: 60, leeway: .seconds(10))
        timer.setEventHandler { [weak self] in _ = self?.sampleTraffic() }
        timer.resume()
        saveTimer = timer
    }

    private func endSession(failure: TunnelFailure?) {
        saveTimer?.cancel()
        saveTimer = nil
        if let core {
            _ = sampleTraffic()
            core.stop()
        }
        core = nil
        if let failure { logs.append("[tunnel] \(failure.message)") }
        // Nil when the App Group is missing; the app reads the error from
        // NEVPNConnection then.
        guard let store else { return }
        store.logs = logs.after(0)
        if let failure { store.record(failure: failure) }
        store.isRunning = false
    }

    func coreStopped(_ message: String) {
        queue.async { [self] in
            guard core != nil else { return }
            let failure = TunnelFailure(type: "core_crashed", message: message)
            endSession(failure: failure)
            cancelTunnelWithError(failure)
        }
    }

    // MARK: messages from the app

    override func handleAppMessage(_ data: Data, completionHandler: ((Data?) -> Void)?) {
        queue.async { [self] in
            guard let message = try? JSONDecoder().decode(TunnelMessage.self, from: data) else {
                completionHandler?(nil)
                return
            }
            if message.command == .clearLogs { logs.clear() }
            let reply = TunnelReply(
                traffic: message.command == .poll ? sampleTraffic() : nil,
                logs: logs.after(message.after)
            )
            completionHandler?(try? JSONEncoder().encode(reply))
        }
    }

    /// Reads the counters and adds what is new to the persistent total.
    private func sampleTraffic() -> TunnelTraffic? {
        guard let traffic = core?.traffic() else { return nil }
        store.addTraffic(
            upload: max(0, traffic.uplink - savedTraffic.uplink),
            download: max(0, traffic.downlink - savedTraffic.downlink)
        )
        savedTraffic = (traffic.uplink, traffic.downlink)
        return traffic
    }

    // MARK: network settings

    func apply(_ settings: NEPacketTunnelNetworkSettings) throws {
        let done = DispatchSemaphore(value: 0)
        var failure: Error?
        setTunnelNetworkSettings(settings) { error in
            failure = error
            done.signal()
        }
        done.wait()
        if let failure {
            throw TunnelFailure.startFailed("Network settings were rejected: \(failure.localizedDescription)")
        }
    }

    var coversAllNetworks: Bool { protocolConfiguration.includeAllNetworks }
}
