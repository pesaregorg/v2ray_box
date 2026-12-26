import Foundation
import NetworkExtension

extension NEPacketTunnelNetworkSettings {
    /// Settings of the tunnel described by a request. In proxy mode nothing is
    /// routed: the tunnel only keeps the extension, and with it the local
    /// inbounds, running in the background.
    static func make(for request: TunnelRequest, coversAllNetworks: Bool) throws -> NEPacketTunnelNetworkSettings {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        guard request.isVpn else {
            let ipv4 = NEIPv4Settings(addresses: ["172.19.0.1"], subnetMasks: ["255.255.255.252"])
            ipv4.includedRoutes = []
            settings.ipv4Settings = ipv4
            return settings
        }
        guard let tun = request.tun else {
            throw TunnelFailure.invalidConfig("VPN mode needs the 'tun' section of the start request")
        }
        guard let address4 = CIDR(tun.address4), !address4.isIPv6 else {
            throw TunnelFailure.invalidConfig("Bad tunnel address '\(tun.address4)'")
        }
        settings.mtu = NSNumber(value: tun.mtu)

        let ipv4 = NEIPv4Settings(addresses: [address4.address], subnetMasks: [address4.mask])
        // The tunnel subnet and the DNS servers are routed explicitly, because
        // they usually lie inside the private ranges excluded below.
        var included4 = [NEIPv4Route.default(), address4.route4]
        let dns = tun.dnsServers.compactMap { CIDR($0) }
        included4 += dns.filter { !$0.isIPv6 }.map(\.route4)
        if coversAllNetworks { included4.append(.appleServices) }
        ipv4.includedRoutes = included4
        ipv4.excludedRoutes = tun.bypassLan ? CIDR.lan4.map(\.route4) : []
        settings.ipv4Settings = ipv4

        // Without an IPv6 address iOS would send IPv6 traffic around the
        // tunnel, so an IPv4-only request still captures it.
        let address6 = tun.address6.flatMap(CIDR.init) ?? CIDR("fdfe:dcba:9876::1/126")!
        let ipv6 = NEIPv6Settings(addresses: [address6.address], networkPrefixLengths: [NSNumber(value: address6.prefix)])
        ipv6.includedRoutes = [NEIPv6Route.default(), address6.route6] + dns.filter(\.isIPv6).map(\.route6)
        ipv6.excludedRoutes = tun.bypassLan ? CIDR.lan6.map(\.route6) : []
        settings.ipv6Settings = ipv6

        if !dns.isEmpty {
            let dnsSettings = NEDNSSettings(servers: dns.map(\.address))
            dnsSettings.matchDomains = [""]
            settings.dnsSettings = dnsSettings
        }
        return settings
    }
}

extension NEIPv4Route {
    /// iOS 27.3 can send push traffic around a tunnel that has only the default
    /// route, even with `includeAllNetworks` (see sing-box-for-apple 1.14.11).
    static var appleServices: NEIPv4Route {
        NEIPv4Route(destinationAddress: "17.0.0.0", subnetMask: "255.0.0.0")
    }
}

/// An address with an optional prefix length, such as `172.19.0.1/30`.
struct CIDR: Equatable {
    let address: String
    let prefix: Int
    let isIPv6: Bool

    init?(_ text: String) {
        let parts = text.split(separator: "/", maxSplits: 1).map(String.init)
        guard let address = parts.first else { return nil }
        var v4 = in_addr()
        var v6 = in6_addr()
        if inet_pton(AF_INET, address, &v4) == 1 {
            isIPv6 = false
        } else if inet_pton(AF_INET6, address, &v6) == 1 {
            isIPv6 = true
        } else {
            return nil
        }
        let bits = isIPv6 ? 128 : 32
        guard let prefix = parts.count > 1 ? Int(parts[1]) : bits, (0 ... bits).contains(prefix) else { return nil }
        self.address = address
        self.prefix = prefix
    }

    /// Dotted IPv4 netmask.
    var mask: String {
        let value = prefix == 0 ? 0 : UInt32.max << (32 - UInt32(prefix))
        return [24, 16, 8, 0].map { String((value >> $0) & 0xFF) }.joined(separator: ".")
    }

    var route4: NEIPv4Route { NEIPv4Route(destinationAddress: address, subnetMask: mask) }
    var route6: NEIPv6Route { NEIPv6Route(destinationAddress: address, networkPrefixLength: NSNumber(value: prefix)) }

    static let lan4 = [
        "10.0.0.0/8", "100.64.0.0/10", "169.254.0.0/16", "172.16.0.0/12", "192.168.0.0/16",
        "224.0.0.0/4", "255.255.255.255/32",
    ].map { CIDR($0)! }

    static let lan6 = ["fc00::/7", "fe80::/10", "ff00::/8"].map { CIDR($0)! }
}
