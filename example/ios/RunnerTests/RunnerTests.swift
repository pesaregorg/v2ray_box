import NetworkExtension
import XCTest

@testable import v2ray_box

/// The app side of the plugin.
final class RunnerTests: XCTestCase {
    func testSpeedIsDeltaOverElapsedTime() {
        var meter = SpeedMeter()
        XCTAssertNil(meter.payload(for: TunnelTraffic(time: 10, uplink: 1000, downlink: 0)), "no speed yet")
        let payload = meter.payload(for: TunnelTraffic(time: 12, uplink: 2000, downlink: 500, connectionsIn: 3))
        XCTAssertEqual(payload, [
            "uplink": 500, "downlink": 250, "uplink-total": 2000, "downlink-total": 500, "connections-in": 3,
        ])
        XCTAssertNil(meter.payload(for: TunnelTraffic(time: 12, uplink: 2000, downlink: 500)), "same sample")
        XCTAssertNil(meter.payload(for: TunnelTraffic(time: 13, uplink: 5, downlink: 5)), "counters were reset")
        XCTAssertNotNil(meter.payload(for: TunnelTraffic(time: 14, uplink: 6, downlink: 6)))
    }

    func testStatusMapping() {
        XCTAssertEqual(TunnelController.status(for: .connecting, isStartPending: false), .starting)
        XCTAssertEqual(TunnelController.status(for: .reasserting, isStartPending: false), .starting)
        XCTAssertEqual(TunnelController.status(for: .connected, isStartPending: false), .started)
        XCTAssertEqual(TunnelController.status(for: .disconnecting, isStartPending: false), .stopping)
        XCTAssertEqual(TunnelController.status(for: .disconnected, isStartPending: false), .stopped)
        XCTAssertEqual(TunnelController.status(for: .disconnected, isStartPending: true), .starting, "replacing a connection")
    }

    func testOptionsFallBackToInfoPlist() {
        let info: [String: Any] = ["V2rayBoxAppGroup": "group.plist", "CFBundleDisplayName": "App"]
        let found: [TunnelEngine: String] = [.xray: "a.xray"]
        let defaults = IosOptions([:], info: info, installedTunnels: found)
        XCTAssertEqual(defaults.appGroup, "group.plist")
        XCTAssertEqual(defaults.tunnels, found)
        XCTAssertEqual(defaults.vpnDescription, "App")
        let given = IosOptions(
            ["appGroup": "group.dart", "singboxTunnelBundleId": "a.box", "xrayTunnelBundleId": NSNull(), "killSwitch": true],
            info: info, installedTunnels: found
        )
        XCTAssertEqual(given.appGroup, "group.dart")
        XCTAssertEqual(given.tunnels, [.xray: "a.xray", .singbox: "a.box"])
        XCTAssertTrue(given.killSwitch)
    }

    /// Hosted by the example app, which embeds both extensions.
    func testFindsEmbeddedExtensions() {
        XCTAssertEqual(IosOptions.installedTunnels(in: .main), [
            .xray: "com.example.v2rayBoxExample.XrayTunnel",
            .singbox: "com.example.v2rayBoxExample.SingboxTunnel",
        ])
    }

    func testAuxSlotHoldsOneInstance() {
        final class Core: V2rayBoxAuxCore {
            var running = false
            let version = "1"
            func validate(_: String) -> String { "" }
            func start(_ config: String) throws {
                if config == "bad" { throw NSError(domain: "t", code: 1) }
                running = true
            }
            func stop() { running = false }
        }
        let core = Core()
        let slot = AuxSlot(core: core)
        func start(_ config: String) -> Result<Int, PluginError> {
            let done = expectation(description: config)
            var result: Result<Int, PluginError>!
            slot.start(config) { result = $0; done.fulfill() }
            wait(for: [done], timeout: 5)
            return result
        }
        func stop(_ handle: Int?) {
            let done = expectation(description: "stop")
            slot.stop(handle) { done.fulfill() }
            wait(for: [done], timeout: 5)
        }
        func code(_ result: Result<Int, PluginError>) -> String? {
            if case let .failure(error) = result { return error.code }
            return nil
        }
        XCTAssertEqual(code(start("bad")), "start_failed")
        guard case let .success(handle) = start("a") else { return XCTFail("the slot was not freed") }
        XCTAssertEqual(code(start("b")), "busy")
        stop(handle - 1)
        XCTAssertTrue(core.running, "a stale handle must not stop the current instance")
        stop(handle)
        XCTAssertFalse(core.running)
        XCTAssertNil(code(start("c")))
        stop(nil)
        XCTAssertFalse(core.running)
    }
}
