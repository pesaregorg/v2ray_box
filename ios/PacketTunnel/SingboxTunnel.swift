// Add this file, with LibboxPlatform.swift, to the tunnel extension that links
// Libbox.xcframework. An extension runs one engine: two Go runtimes cannot
// share a process, so XrayTunnel.swift belongs to a second extension.

import Foundation
import Libbox
import NetworkExtension

/// `NSExtensionPrincipalClass`.
final class PacketTunnelProvider: TunnelProvider {
    override class var engine: TunnelEngine { .singbox }
    override func makeCore() -> TunnelCore { SingboxCore(host: self) }
}

final class SingboxCore: NSObject, TunnelCore {
    private unowned let host: TunnelHost
    private let platform = LibboxPlatform()
    private var server: LibboxCommandServer?
    private var client: LibboxCommandClient?
    private let lock = NSLock()
    private var latest: TunnelTraffic?

    init(host: TunnelHost) {
        self.host = host
        super.init()
        platform.isNetworkExtension = true
        platform.coversAllNetworks = host.coversAllNetworks
        platform.openTunnel = { [unowned host] options in
            try host.apply(.make(for: options, coversAllNetworks: host.coversAllNetworks))
            let fd = LibboxGetTunnelFileDescriptor()
            guard fd >= 0 else { throw TunnelFailure.startFailed("The utun file descriptor was not found") }
            return fd
        }
        platform.onStop = { [weak host] in host?.coreStopped("sing-box stopped") }
    }

    var version: String { LibboxVersion() }

    func start(_ request: TunnelRequest) throws {
        let store = host.store!
        let options = LibboxSetupOptions()
        options.basePath = store.container.path
        options.workingPath = store.dataDirectory.appendingPathComponent("singbox").path
        options.tempPath = FileManager.default.temporaryDirectory.path
        options.logMaxLines = TunnelLogBuffer.capacity
        options.crashReportSource = "NetworkExtension"
        // Sets Go's memory limit to 80 % of what iOS grants an extension and
        // closes connections before the limit is hit.
        options.oomKillerEnabled = true
        var error: NSError?
        LibboxSetup(options, &error)
        if let error { throw TunnelFailure.startFailed(error.localizedDescription) }

        guard let server = LibboxNewCommandServer(platform, platform, &error) else {
            throw TunnelFailure.startFailed(error?.localizedDescription ?? "The libbox command server was not created")
        }
        self.server = server
        do {
            try server.start()
        } catch {
            throw TunnelFailure.startFailed(error.localizedDescription)
        }

        // In VPN mode libbox applies the settings when it opens the tunnel.
        if !request.isVpn {
            try host.apply(.make(for: request, coversAllNetworks: false))
        }
        do {
            try server.startOrReloadService(request.config, options: LibboxOverrideOptions())
        } catch {
            // Tell a bad config from a start problem such as a used port.
            var configError: NSError?
            LibboxCheckConfig(request.config, &configError)
            throw configError.map { TunnelFailure.invalidConfig($0.localizedDescription) }
                ?? .startFailed(error.localizedDescription)
        }
        // Not earlier: libbox refuses log subscribers without a service, and it
        // replays the lines written so far.
        connectClient()
    }

    func stop() {
        platform.onStop = {}
        try? client?.disconnect()
        client = nil
        try? server?.closeService()
        server?.close()
        server = nil
    }

    func traffic() -> TunnelTraffic? {
        lock.lock()
        defer { lock.unlock() }
        return latest
    }

    /// Logs and traffic come over libbox's own command socket.
    private func connectClient() {
        let options = LibboxCommandClientOptions()
        options.addCommand(LibboxCommandLog)
        options.addCommand(LibboxCommandStatus)
        options.statusInterval = Int64(NSEC_PER_SEC)
        client = LibboxNewCommandClient(self, options)
        do {
            try client?.connect()
        } catch {
            host.logs.append("[tunnel] No logs or traffic from sing-box: \(error.localizedDescription)")
        }
    }
}

extension SingboxCore: LibboxCommandClientHandlerProtocol {
    func writeLogs(_ messageList: LibboxLogIteratorProtocol?) {
        guard let messageList else { return }
        while messageList.hasNext() {
            if let entry = messageList.next() { host.logs.append(entry.message) }
        }
    }

    func writeStatus(_ message: LibboxStatusMessage?) {
        guard let message, message.trafficAvailable else { return }
        lock.lock()
        defer { lock.unlock() }
        latest = TunnelTraffic(
            time: TunnelTraffic.now(),
            uplink: message.uplinkTotal,
            downlink: message.downlinkTotal,
            connectionsIn: Int(message.connectionsIn),
            connectionsOut: Int(message.connectionsOut)
        )
    }

    func clearLogs() {}
    func connected() {}
    func disconnected(_: String?) {}
    func setDefaultLogLevel(_: Int32) {}
    func initializeClashMode(_: LibboxStringIteratorProtocol?, currentMode _: String?) {}
    func updateClashMode(_: String?) {}
    func write(_: LibboxConnectionEvents?) {}
    func writeGroups(_: LibboxOutboundGroupIteratorProtocol?) {}
    func writeOutbounds(_: LibboxOutboundGroupItemIteratorProtocol?) {}
}

extension NEPacketTunnelNetworkSettings {
    /// The tunnel of a sing-box config. The `tun` inbound is the authority
    /// here: its addresses, routes and DNS, not the request's `tun` section.
    static func make(for options: LibboxTunOptionsProtocol, coversAllNetworks: Bool) throws -> NEPacketTunnelNetworkSettings {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        settings.mtu = NSNumber(value: options.getMTU())
        let address4 = options.getInet4Address().prefixes
        let address6 = options.getInet6Address().prefixes
        let ipv4 = NEIPv4Settings(addresses: address4.map { $0.address() }, subnetMasks: address4.map { $0.mask() })
        let ipv6 = NEIPv6Settings(
            addresses: address6.map { $0.address() },
            networkPrefixLengths: address6.map { NSNumber(value: $0.prefix()) }
        )
        if options.getAutoRoute() {
            let routes4 = options.getInet4RouteAddress().prefixes.map(\.route4)
            ipv4.includedRoutes = routes4.isEmpty ? [.default()] : routes4
            if coversAllNetworks, routes4.isEmpty { ipv4.includedRoutes?.append(.appleServices) }
            ipv4.excludedRoutes = options.getInet4RouteExcludeAddress().prefixes.map(\.route4)

            let routes6 = options.getInet6RouteAddress().prefixes.map(\.route6)
            ipv6.includedRoutes = routes6.isEmpty ? [.default()] : routes6
            ipv6.excludedRoutes = options.getInet6RouteExcludeAddress().prefixes.map(\.route6)

            if options.getDNSMode()?.value != LibboxDNSModeDisabled {
                let servers = try options.getDNSServerAddress()
                var addresses: [String] = []
                while servers.hasNext() { addresses.append(servers.next()) }
                if !addresses.isEmpty {
                    let dns = NEDNSSettings(servers: addresses)
                    dns.matchDomains = [""]
                    settings.dnsSettings = dns
                }
            }
        }
        settings.ipv4Settings = ipv4
        settings.ipv6Settings = ipv6
        return settings
    }
}

private extension Optional where Wrapped == LibboxRoutePrefixIteratorProtocol {
    var prefixes: [LibboxRoutePrefix] {
        var result: [LibboxRoutePrefix] = []
        while let iterator = self, iterator.hasNext(), let prefix = iterator.next() { result.append(prefix) }
        return result
    }
}

private extension LibboxRoutePrefix {
    var route4: NEIPv4Route { NEIPv4Route(destinationAddress: address(), subnetMask: mask()) }
    var route6: NEIPv6Route { NEIPv6Route(destinationAddress: address(), networkPrefixLength: NSNumber(value: prefix())) }
}
