import NetworkExtension
import XCTest

/// The logic shared by the app and both extensions; needs no core.
final class SharedTests: XCTestCase {
    private func request(_ mode: String = "vpn", tun: String) throws -> TunnelRequest {
        let json = """
        {"engine":"xray","mode":"\(mode)","name":"n","config":"{}","session":"s","stats":null,"tun":\(tun)}
        """
        return try JSONDecoder().decode(TunnelRequest.self, from: Data(json.utf8))
    }

    func testCIDR() {
        XCTAssertEqual(CIDR("172.19.0.1/30")?.mask, "255.255.255.252")
        XCTAssertEqual(CIDR("0.0.0.0/0")?.mask, "0.0.0.0")
        XCTAssertEqual(CIDR("1.1.1.1")?.prefix, 32)
        XCTAssertEqual(CIDR("fd00::1/126")?.isIPv6, true)
        for bad in ["", "x", "1.2.3/8", "1.2.3.4/33", "1.2.3.4/x", "::1/129"] { XCTAssertNil(CIDR(bad), bad) }
    }

    func testVpnSettings() throws {
        let tun = #"{"mtu":1400,"address4":"172.19.0.1/30","address6":null,"dnsServers":["172.19.0.2","2606:4700::1111"],"bypassLan":true}"#
        let settings = try NEPacketTunnelNetworkSettings.make(for: request(tun: tun), coversAllNetworks: true)
        XCTAssertEqual(settings.mtu, 1400)
        let included = settings.ipv4Settings?.includedRoutes?.map(\.destinationAddress)
        XCTAssertEqual(included, ["0.0.0.0", "172.19.0.1", "172.19.0.2", "17.0.0.0"])
        XCTAssertEqual(settings.ipv4Settings?.excludedRoutes?.count, CIDR.lan4.count)
        XCTAssertEqual(settings.dnsSettings?.servers, ["172.19.0.2", "2606:4700::1111"])
        // IPv6 is captured even when the request has no IPv6 address.
        XCTAssertEqual(settings.ipv6Settings?.includedRoutes?.map(\.destinationAddress), ["::", "fdfe:dcba:9876::1", "2606:4700::1111"])
    }

    func testProxySettingsRouteNothing() throws {
        let settings = try NEPacketTunnelNetworkSettings.make(for: request("proxy", tun: "null"), coversAllNetworks: false)
        XCTAssertEqual(settings.ipv4Settings?.includedRoutes, [])
        XCTAssertNil(settings.ipv6Settings)
        XCTAssertNil(settings.dnsSettings)
    }

    func testVpnNeedsTun() {
        XCTAssertThrowsError(try NEPacketTunnelNetworkSettings.make(for: request(tun: "null"), coversAllNetworks: false)) {
            XCTAssertEqual(($0 as? TunnelFailure)?.type, "invalid_config")
        }
    }

    func testLogBuffer() {
        let buffer = TunnelLogBuffer()
        let start = buffer.after(0).last
        buffer.append("\u{1B}[31mred\u{1B}[0m\nsecond\n\n")
        XCTAssertEqual(buffer.after(start).lines, ["red", "second"])
        XCTAssertEqual(buffer.after(start + 1).lines, ["second"])
        XCTAssertEqual(buffer.after(start + 2).lines, [])
        for i in 0 ..< 600 { buffer.append("line \(i)") }
        XCTAssertEqual(buffer.after(0).lines.count, 500)
        XCTAssertEqual(buffer.after(0).lines.last, "line 599")
        buffer.clear()
        XCTAssertEqual(buffer.after(0).lines, [])
    }

    func testStore() throws {
        let store = try TestStore.make()
        XCTAssertNil(store.loadRequest())
        let arguments: [String: Any] = [
            "engine": "singbox", "mode": "proxy", "name": "n", "config": "{}", "bridgeConfig": NSNull(), "tun": NSNull(),
            "stats": NSNull(), "session": "opaque", "perApp": ["mode": "off", "packages": [String]()],
        ]
        try store.save(request: arguments)
        XCTAssertEqual(store.loadRequest()?.session, "opaque")
        XCTAssertThrowsError(try store.save(request: ["engine": "xray"]))
        XCTAssertEqual(store.loadRequest()?.session, "opaque", "a bad request must not replace the stored one")

        store.record(failure: .startFailed("why"))
        XCTAssertEqual(store.takeFailure(), .startFailed("why"))
        XCTAssertNil(store.takeFailure())

        store.addTraffic(upload: 5, download: 7)
        store.addTraffic(upload: 1, download: 1)
        XCTAssertEqual(store.totalTraffic.upload, 6)
        XCTAssertEqual(store.totalTraffic.download, 8)
        store.resetTraffic()
        XCTAssertEqual(store.totalTraffic.download, 0)

        store[setting: "k"] = "v"
        XCTAssertEqual(store[setting: "k"], "v")
        store[setting: "k"] = nil
        XCTAssertNil(store[setting: "k"])

        let values = try store.dataDirectory.resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(values.isExcludedFromBackup, true)
    }
}
