// Add this file to the tunnel extension that links LibXray.xcframework, and to
// no other target. An extension runs one engine: two Go runtimes cannot share a
// process, so SingboxTunnel.swift belongs to a second extension.

import Foundation
import LibXray
import Network
import NetworkExtension

/// `NSExtensionPrincipalClass`.
final class PacketTunnelProvider: TunnelProvider {
    override class var engine: TunnelEngine { .xray }
    override func makeCore() -> TunnelCore { XrayCore(host: self) }
}

final class XrayCore: TunnelCore {
    private unowned let host: TunnelHost
    private var stats: TunnelRequest.Stats?
    private var pathMonitor: NWPathMonitor?
    private static var outputPipe: Pipe?

    init(host: TunnelHost) {
        self.host = host
    }

    var version: String {
        (try? Self.invoke("xrayVersion"))?["version"] as? String ?? ""
    }

    func start(_ request: TunnelRequest) throws {
        captureOutput()
        try host.apply(.make(for: request, coversAllNetworks: host.coversAllNetworks))
        var config = request.config
        if request.isVpn {
            guard let fd = Self.tunnelFileDescriptor() else {
                throw TunnelFailure.startFailed("The utun file descriptor was not found")
            }
            config = try Self.setTunnel(fd: fd, in: config)
        }
        // A leftover of an earlier session in this process would block the start.
        _ = try? Self.invoke("stopXray")
        do {
            try Self.invoke("runXray", ["xrayJson": config])
        } catch let failure as TunnelFailure {
            // Tell a bad config from a start problem such as a used port.
            guard (try? Self.invoke("testXray", ["xrayJson": config])) == nil else { throw failure }
            throw TunnelFailure.invalidConfig(failure.message)
        }
        stats = request.stats
        watchNetwork()
    }

    func stop() {
        pathMonitor?.cancel()
        pathMonitor = nil
        _ = try? Self.invoke("stopXray")
    }

    // MARK: traffic

    func traffic() -> TunnelTraffic? {
        guard let stats, let url = URL(string: "http://\(stats.address)/debug/vars") else { return nil }
        let done = DispatchSemaphore(value: 0)
        var body: Data?
        URLSession.shared.dataTask(with: URLRequest(url: url, timeoutInterval: 2)) { data, _, _ in
            body = data
            done.signal()
        }.resume()
        done.wait()
        return body.flatMap { Self.traffic(fromVars: $0, tags: stats.outboundTags) }
    }

    /// Sums the counters of `tags` in a `/debug/vars` response. A tag without
    /// traffic is not listed yet and counts as zero.
    static func traffic(fromVars data: Data, tags: [String]) -> TunnelTraffic? {
        struct Vars: Decodable {
            struct Counter: Decodable {
                var uplink: Int64?
                var downlink: Int64?
            }

            struct Stats: Decodable { var outbound: [String: Counter]? }
            var stats: Stats?
        }
        guard let stats = (try? JSONDecoder().decode(Vars.self, from: data))?.stats else { return nil }
        let counters = tags.compactMap { stats.outbound?[$0] }
        return TunnelTraffic(
            time: TunnelTraffic.now(),
            uplink: counters.reduce(0) { $0 + ($1.uplink ?? 0) },
            downlink: counters.reduce(0) { $0 + ($1.downlink ?? 0) }
        )
    }

    // MARK: libXray

    @discardableResult
    static func invoke(_ method: String, _ payload: [String: Any]? = nil) throws -> [String: Any] {
        var request: [String: Any] = ["apiVersion": 3, "method": method]
        request["payload"] = payload
        let text = String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self)
        let response = text.withCString { CGoInvoke(UnsafeMutablePointer(mutating: $0)) }
        guard let response else { throw TunnelFailure.startFailed("libXray returned nothing") }
        defer { CGoFree(response) }
        let json = try JSONSerialization.jsonObject(with: Data(String(cString: response).utf8)) as? [String: Any]
        guard json?["success"] as? Bool == true else {
            throw TunnelFailure.startFailed(json?["error"] as? String ?? "libXray \(method) failed")
        }
        return json?["data"] as? [String: Any] ?? [:]
    }

    /// The one config edit a platform makes: root `env["xray.tun.fd"]`.
    static func setTunnel(fd: Int32, in config: String) throws -> String {
        guard var root = try? JSONSerialization.jsonObject(with: Data(config.utf8)) as? [String: Any] else {
            throw TunnelFailure.invalidConfig("The Xray config is not a JSON object")
        }
        var env = root["env"] as? [String: Any] ?? [:]
        env["xray.tun.fd"] = String(fd)
        root["env"] = env
        return String(decoding: try JSONSerialization.data(withJSONObject: root), as: UTF8.self)
    }

    /// NetworkExtension does not expose the descriptor of its utun socket.
    static func tunnelFileDescriptor() -> Int32? {
        var name = [CChar](repeating: 0, count: Int(IFNAMSIZ))
        return (0 ... 1024).first { fd in
            var length = socklen_t(name.count)
            // SYSPROTO_CONTROL, UTUN_OPT_IFNAME
            return getsockopt(fd, 2, 2, &name, &length) == 0 && String(cString: name).hasPrefix("utun")
        }
    }

    // MARK: logs and network changes

    /// Xray logs to stdout. The pipe lives as long as the process.
    private func captureOutput() {
        let pipe = Self.outputPipe ?? Pipe()
        if Self.outputPipe == nil {
            dup2(pipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
            Self.outputPipe = pipe
        }
        let logs = host.logs
        var pending = Data()
        pipe.fileHandleForReading.readabilityHandler = { handle in
            pending.append(handle.availableData)
            guard let end = pending.lastIndex(of: UInt8(ascii: "\n")) else { return }
            logs.append(String(decoding: pending[...end], as: UTF8.self))
            pending = Data(pending[pending.index(after: end)...])
        }
    }

    /// Drops connections of the previous network so that Xray dials again.
    /// Needs `"libxray.conntrack": "true"` in the config's `env`; without it
    /// libXray returns an error and nothing changes.
    private func watchNetwork() {
        let monitor = NWPathMonitor()
        var current: String?
        monitor.pathUpdateHandler = { path in
            guard path.status == .satisfied else { return }
            let interface = path.availableInterfaces.first { $0.type != .other }?.name
            if let current, current != interface { _ = try? Self.invoke("resetConnections", [:]) }
            current = interface
        }
        monitor.start(queue: DispatchQueue(label: "v2ray_box.path"))
        pathMonitor = monitor
    }
}
