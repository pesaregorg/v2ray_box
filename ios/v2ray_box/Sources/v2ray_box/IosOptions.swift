import Foundation

/// `IosOptions.toMap()`, completed from the app bundle.
struct IosOptions: Equatable {
    var appGroup: String
    var tunnels: [TunnelEngine: String]
    var vpnDescription: String
    var killSwitch: Bool
    var onDemand: Bool

    init(_ map: [String: Any] = [:], bundle: Bundle = .main) {
        self.init(map, info: bundle.infoDictionary ?? [:], installedTunnels: Self.installedTunnels(in: bundle))
    }

    init(_ map: [String: Any], info: [String: Any], installedTunnels: [TunnelEngine: String]) {
        appGroup = map["appGroup"] as? String ?? info["V2rayBoxAppGroup"] as? String ?? ""
        tunnels = installedTunnels
        tunnels[.xray] = map["xrayTunnelBundleId"] as? String ?? tunnels[.xray]
        tunnels[.singbox] = map["singboxTunnelBundleId"] as? String ?? tunnels[.singbox]
        vpnDescription = map["vpnDescription"] as? String
            ?? info["CFBundleDisplayName"] as? String
            ?? info["CFBundleName"] as? String
            ?? "VPN"
        killSwitch = map["killSwitch"] as? Bool ?? false
        onDemand = map["onDemand"] as? Bool ?? false
    }

    /// Bundle identifiers of the embedded tunnel extensions, by the engine each
    /// names in its `Info.plist`.
    static func installedTunnels(in bundle: Bundle) -> [TunnelEngine: String] {
        guard
            let plugIns = bundle.builtInPlugInsURL,
            let items = try? FileManager.default.contentsOfDirectory(at: plugIns, includingPropertiesForKeys: nil)
        else { return [:] }
        var found: [TunnelEngine: String] = [:]
        for item in items where item.pathExtension == "appex" {
            guard
                let tunnel = Bundle(url: item),
                let engine = (tunnel.object(forInfoDictionaryKey: TunnelEngine.infoKey) as? String).flatMap(TunnelEngine.init)
            else { continue }
            found[engine] = tunnel.bundleIdentifier
        }
        return found
    }
}
