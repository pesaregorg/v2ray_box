import XCTest

/// Runs the real Xray-core in the test process.
final class XrayCoreTests: XCTestCase {
    private func request(_ config: String, stats: String = "null") throws -> TunnelRequest {
        let json: [String: Any] = [
            "engine": "xray", "mode": "proxy", "name": "", "config": config, "session": "",
            "stats": try JSONSerialization.jsonObject(with: Data(stats.utf8), options: .fragmentsAllowed),
        ]
        return try JSONDecoder().decode(TunnelRequest.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testVersion() throws {
        let host = try TestHost()
        XCTAssertEqual(XrayCore(host: host).version, "26.12.22")
    }

    func testProxyCarriesTrafficAndReportsStatsAndLogs() throws {
        let server = TestServer()
        let host = try TestHost()
        let core = XrayCore(host: host)
        let config = """
        {"env":{"libxray.conntrack":"true"},"log":{"loglevel":"info"},"stats":{},"metrics":{"listen":"127.0.0.1:28902"},
         "policy":{"system":{"statsOutboundUplink":true,"statsOutboundDownlink":true}},
         "inbounds":[{"tag":"http-in","protocol":"http","listen":"127.0.0.1","port":28901}],
         "outbounds":[{"tag":"proxy","protocol":"freedom","settings":{"redirect":"127.0.0.1:\(server.port)"}}]}
        """
        try core.start(request(config, stats: #"{"type":"xray","address":"127.0.0.1:28902","outboundTags":["proxy"]}"#))
        XCTAssertEqual(host.applied.count, 1)
        XCTAssertEqual(try fetch(server, proxyPort: 28901), TestServer.bodySize)
        XCTAssertTrue(eventually { (core.traffic()?.downlink ?? 0) >= Int64(TestServer.bodySize) })
        XCTAssertTrue(eventually { host.logs.after(0).lines.contains { $0.contains("localtest.invalid") } })
        XCTAssertNoThrow(try XrayCore.invoke("resetConnections", [:]))
        core.stop()
        XCTAssertNil(core.traffic())

        // The process outlives a session, so a second start must work.
        try core.start(request(config))
        XCTAssertEqual(try fetch(server, proxyPort: 28901), TestServer.bodySize)
        core.stop()
    }

    func testFailuresAreClassified() throws {
        let host = try TestHost()
        let core = XrayCore(host: host)
        XCTAssertThrowsError(try core.start(request(#"{"outbounds":[{"protocol":"nonsense"}]}"#))) {
            XCTAssertEqual(($0 as? TunnelFailure)?.type, "invalid_config")
            XCTAssertTrue($0.localizedDescription.contains("nonsense"), $0.localizedDescription)
        }
        let busy = """
        {"inbounds":[{"protocol":"http","listen":"127.0.0.1","port":\(busyPort())}],"outbounds":[{"protocol":"freedom"}]}
        """
        XCTAssertThrowsError(try core.start(request(busy))) {
            XCTAssertEqual(($0 as? TunnelFailure)?.type, "start_failed")
        }
    }

    /// A socket pair stands in for the utun socket: Xray must read packets from
    /// the descriptor in `env["xray.tun.fd"]` and answer an ICMP echo on it.
    func testTunDescriptor() throws {
        var pair: [Int32] = [0, 0]
        XCTAssertEqual(socketpair(AF_UNIX, SOCK_DGRAM, 0, &pair), 0)
        let config = try XrayCore.setTunnel(fd: pair[1], in: """
        {"env":{"kept":"1"},"inbounds":[{"tag":"tun-in","protocol":"tun","settings":{"mtu":1500}}],"outbounds":[{"protocol":"freedom"}]}
        """)
        let env = (try JSONSerialization.jsonObject(with: Data(config.utf8)) as? [String: Any])?["env"] as? [String: String]
        XCTAssertEqual(env, ["kept": "1", "xray.tun.fd": "\(pair[1])"])
        try XrayCore.invoke("runXray", ["xrayJson": config])
        defer { _ = try? XrayCore.invoke("stopXray") }

        func checksum(_ bytes: [UInt8]) -> [UInt8] {
            var sum: UInt32 = 0
            for i in stride(from: 0, to: bytes.count, by: 2) { sum += UInt32(bytes[i]) << 8 | UInt32(bytes[i + 1]) }
            while sum > 0xFFFF { sum = (sum & 0xFFFF) + (sum >> 16) }
            return [UInt8(~sum >> 8 & 0xFF), UInt8(~sum & 0xFF)]
        }
        var icmp: [UInt8] = [8, 0, 0, 0, 0, 1, 0, 1, 1, 2, 3, 4]
        icmp.replaceSubrange(2 ..< 4, with: checksum(icmp))
        var ip: [UInt8] = [0x45, 0, 0, 32, 0, 1, 0, 0, 64, 1, 0, 0, 172, 19, 0, 1, 1, 1, 1, 1]
        ip.replaceSubrange(10 ..< 12, with: checksum(ip))
        let packet = [0, 0, 0, 2] + ip + icmp
        XCTAssertEqual(write(pair[0], packet, packet.count), packet.count)

        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(pair[0], SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var reply = [UInt8](repeating: 0, count: 2048)
        let count = read(pair[0], &reply, reply.count)
        XCTAssertEqual(count, packet.count)
        XCTAssertEqual(Array(reply[16 ..< 20]), [1, 1, 1, 1], "source of the reply")
        XCTAssertEqual(reply[24], 0, "ICMP echo reply")
    }

    func testStatsParsing() {
        let vars = Data(#"{"stats":{"outbound":{"proxy-1":{"uplink":1,"downlink":2},"proxy-2":{"uplink":10,"downlink":20},"direct":{"uplink":99}}}}"#.utf8)
        let traffic = XrayCore.traffic(fromVars: vars, tags: ["proxy-1", "proxy-2", "unused"])
        XCTAssertEqual(traffic?.uplink, 11)
        XCTAssertEqual(traffic?.downlink, 22)
        XCTAssertNil(XrayCore.traffic(fromVars: Data("<html>".utf8), tags: ["proxy"]))
    }
}
