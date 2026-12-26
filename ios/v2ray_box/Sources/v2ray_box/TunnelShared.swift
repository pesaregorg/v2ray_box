// Compiled into the plugin and into every packet tunnel extension: the files,
// defaults and messages the two processes share. Foundation only.

import Foundation

enum TunnelEngine: String {
    case xray
    case singbox

    /// `Info.plist` key of a tunnel extension that names the engine it links.
    static let infoKey = "V2rayBoxEngine"
}

/// The part of `StartRequest.toMap()` the native side reads.
struct TunnelRequest: Decodable, Equatable {
    struct Tun: Decodable, Equatable {
        var mtu: Int
        var address4: String
        var address6: String?
        var dnsServers: [String]
        var bypassLan: Bool
    }

    struct Stats: Decodable, Equatable {
        var type: String
        var address: String
        var outboundTags: [String]
    }

    var engine: String
    var mode: String
    var name: String
    var config: String
    var tun: Tun?
    var stats: Stats?
    var session: String

    var isVpn: Bool { mode == "vpn" }
}

/// Why a session ended; `type` is one of Dart's `VpnAlertType` values.
struct TunnelFailure: Error, Codable, Equatable, LocalizedError {
    var type: String
    var message: String

    var errorDescription: String? { message }

    static func startFailed(_ message: String) -> TunnelFailure {
        TunnelFailure(type: "start_failed", message: message)
    }

    static func invalidConfig(_ message: String) -> TunnelFailure {
        TunnelFailure(type: "invalid_config", message: message)
    }
}

/// Cumulative counters since the core started.
struct TunnelTraffic: Codable, Equatable {
    /// Monotonic seconds at which the counters were read.
    var time: Double
    var uplink: Int64
    var downlink: Int64
    var connectionsIn: Int?
    var connectionsOut: Int?

    /// `DispatchTime` instead of `systemUptime`: not a required-reason API.
    static func now() -> Double {
        Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
    }
}

struct TunnelLogs: Codable, Equatable {
    /// Sequence number of the last line.
    var last: Int64
    var lines: [String]
}

/// App → extension.
struct TunnelMessage: Codable {
    enum Command: String, Codable {
        case poll
        case clearLogs
    }

    var command: Command
    /// Only log lines after this sequence number are returned.
    var after: Int64 = 0
}

/// Extension → app, for `poll`. `traffic` is nil when reading it failed.
struct TunnelReply: Codable {
    var traffic: TunnelTraffic?
    var logs: TunnelLogs
}

/// The last 500 log lines. Sequence numbers start from the wall clock, so they
/// keep growing from one extension process to the next.
final class TunnelLogBuffer {
    static let capacity = 500

    private let lock = NSLock()
    private var lines: [String] = []
    private var last = Int64(Date().timeIntervalSince1970 * 1000)

    func append(_ text: String) {
        let added = text
            .replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
            .split(whereSeparator: \.isNewline)
            .map(String.init)
        guard !added.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        last += Int64(added.count)
        lines.append(contentsOf: added)
        lines.removeFirst(max(0, lines.count - Self.capacity))
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        lines.removeAll()
    }

    func after(_ sequence: Int64) -> TunnelLogs {
        lock.lock()
        defer { lock.unlock() }
        return TunnelLogs(last: last, lines: lines).after(sequence)
    }
}

extension TunnelLogs {
    func after(_ sequence: Int64) -> TunnelLogs {
        let count = min(Int64(lines.count), max(0, last - sequence))
        return TunnelLogs(last: last, lines: Array(lines.suffix(Int(count))))
    }
}

/// Storage in the App Group container.
final class TunnelStore {
    /// Root of the App Group container. libbox binds `command.sock` here: a
    /// deeper directory would exceed the 104-byte limit of `sun_path`.
    let container: URL
    /// `get_data_dir`.
    let dataDirectory: URL
    private let defaults: UserDefaults

    convenience init(appGroup: String) throws {
        guard
            !appGroup.isEmpty,
            let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup),
            let defaults = UserDefaults(suiteName: appGroup)
        else {
            throw TunnelFailure.startFailed(
                "App Group '\(appGroup)' is not available. Add it to the App Groups capability of the app "
                    + "and of every tunnel extension, and pass it in IosOptions.appGroup or the V2rayBoxAppGroup key of Info.plist."
            )
        }
        try self.init(container: container, defaults: defaults)
    }

    init(container: URL, defaults: UserDefaults) throws {
        self.container = container
        self.defaults = defaults
        var directory = container.appendingPathComponent("v2ray_box", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Everything the plugin keeps, configs included, stays out of backups.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        dataDirectory = directory
    }

    // MARK: last request

    private var requestURL: URL { dataDirectory.appendingPathComponent("last_request.json") }

    /// Stores the arguments of `start` and returns them decoded. The extension
    /// always reads this file, so on-demand starts and starts from the Settings
    /// app take the same path as `start`.
    @discardableResult
    func save(request arguments: [String: Any]) throws -> TunnelRequest {
        guard JSONSerialization.isValidJSONObject(arguments) else {
            throw TunnelFailure.invalidConfig("The start request is not JSON")
        }
        let data = try JSONSerialization.data(withJSONObject: arguments)
        let request = try JSONDecoder().decode(TunnelRequest.self, from: data)
        try data.write(to: requestURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return request
    }

    func loadRequest() -> TunnelRequest? {
        guard let data = try? Data(contentsOf: requestURL) else { return nil }
        return try? JSONDecoder().decode(TunnelRequest.self, from: data)
    }

    // MARK: session outcome

    /// Set by the extension for as long as the core runs. Still set after the
    /// tunnel went down means the extension process died.
    var isRunning: Bool {
        get { defaults.bool(forKey: "running") }
        set { defaults.set(newValue, forKey: "running") }
    }

    func record(failure: TunnelFailure?) {
        defaults.set(failure.flatMap { try? JSONEncoder().encode($0) }, forKey: "failure")
    }

    func takeFailure() -> TunnelFailure? {
        guard let data = defaults.data(forKey: "failure") else { return nil }
        defaults.removeObject(forKey: "failure")
        return try? JSONDecoder().decode(TunnelFailure.self, from: data)
    }

    private var logsURL: URL { dataDirectory.appendingPathComponent("last_logs.json") }

    /// Log lines of the last session, readable while the extension is down.
    var logs: TunnelLogs? {
        get {
            (try? Data(contentsOf: logsURL)).flatMap { try? JSONDecoder().decode(TunnelLogs.self, from: $0) }
        }
        set {
            guard let newValue, let data = try? JSONEncoder().encode(newValue) else {
                try? FileManager.default.removeItem(at: logsURL)
                return
            }
            try? data.write(to: logsURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    // MARK: traffic total

    var totalTraffic: (upload: Int64, download: Int64) {
        (Int64(defaults.integer(forKey: "total_up")), Int64(defaults.integer(forKey: "total_down")))
    }

    // ponytail: a reset from the app can race one read-modify-write here and be
    // lost; use a coordinated file if that ever matters.
    func addTraffic(upload: Int64, download: Int64) {
        let total = totalTraffic
        defaults.set(total.upload + upload, forKey: "total_up")
        defaults.set(total.download + download, forKey: "total_down")
    }

    func resetTraffic() {
        defaults.removeObject(forKey: "total_up")
        defaults.removeObject(forKey: "total_down")
    }

    // MARK: settings and core versions

    private var settingsURL: URL { dataDirectory.appendingPathComponent("settings.json") }

    private var settings: [String: String] {
        get {
            (try? Data(contentsOf: settingsURL)).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            try? data.write(to: settingsURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    /// Settings can hold secrets (the login of the local ports), so they live
    /// in the directory that is excluded from backups and not in
    /// `UserDefaults`, which iOS backs up. Only the app writes them.
    subscript(setting key: String) -> String? {
        get { settings[key] }
        set { settings[key] = newValue }
    }

    /// Reported by an extension once it ran; the app cannot ask a core it does
    /// not link.
    subscript(coreVersion engine: TunnelEngine) -> String? {
        get { defaults.string(forKey: "core_version." + engine.rawValue) }
        set { defaults.set(newValue, forKey: "core_version." + engine.rawValue) }
    }
}
