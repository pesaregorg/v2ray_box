import XCTest

/// Runs the real sing-box in the test process.
final class SingboxCoreTests: XCTestCase {
    private func request(_ config: String) throws -> TunnelRequest {
        let json: [String: Any] = ["engine": "singbox", "mode": "proxy", "name": "", "config": config, "session": ""]
        return try JSONDecoder().decode(TunnelRequest.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testProxyCarriesTrafficAndReportsStatsAndLogs() throws {
        let server = TestServer()
        let host = try TestHost()
        let config = """
        {"log":{"level":"info"},"inbounds":[{"type":"mixed","tag":"mixed-in","listen":"127.0.0.1","listen_port":28911}],
         "outbounds":[{"type":"direct","tag":"proxy"}],
         "route":{"rules":[{"action":"route-options","override_address":"127.0.0.1","override_port":\(server.port)}]}}
        """
        // Twice: the process outlives a session.
        for _ in 0 ..< 2 {
            let core = SingboxCore(host: host)
            XCTAssertEqual(core.version, "1.14.11")
            try core.start(request(config))
            XCTAssertEqual(try fetch(server, proxyPort: 28911), TestServer.bodySize)
            XCTAssertTrue(eventually { (core.traffic()?.downlink ?? 0) >= Int64(TestServer.bodySize) })
            XCTAssertTrue(eventually { host.logs.after(0).lines.contains { $0.contains("mixed-in") } })
            core.stop()
        }
        XCTAssertFalse(host.logs.after(0).lines.contains { $0.contains("\u{1B}") })
    }

    func testFailuresAreClassified() throws {
        let host = try TestHost()
        let core = SingboxCore(host: host)
        XCTAssertThrowsError(try core.start(request(#"{"nonsense":1}"#))) {
            XCTAssertEqual(($0 as? TunnelFailure)?.type, "invalid_config")
        }
        core.stop()

        let busy = """
        {"inbounds":[{"type":"mixed","listen":"127.0.0.1","listen_port":\(busyPort())}],"outbounds":[{"type":"direct"}]}
        """
        let second = SingboxCore(host: host)
        XCTAssertThrowsError(try second.start(request(busy))) {
            XCTAssertEqual(($0 as? TunnelFailure)?.type, "start_failed")
        }
        second.stop()
    }
}
