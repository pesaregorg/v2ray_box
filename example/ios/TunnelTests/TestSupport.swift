import Foundation
import Network
import NetworkExtension
import XCTest

enum TestStore {
    /// `/tmp`, because the simulator's own directories exceed `sun_path`.
    static func make() throws -> TunnelStore {
        let id = UUID().uuidString.prefix(8)
        let container = URL(fileURLWithPath: "/tmp/v2ray_box-\(id)")
        try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        return try TunnelStore(container: container, defaults: UserDefaults(suiteName: "v2ray_box-\(id)")!)
    }
}

final class TestHost: TunnelHost {
    let logs = TunnelLogBuffer()
    let store: TunnelStore!
    let coversAllNetworks = false
    private(set) var applied: [NEPacketTunnelNetworkSettings] = []

    init() throws { store = try TestStore.make() }
    func apply(_ settings: NEPacketTunnelNetworkSettings) { applied.append(settings) }
    func coreStopped(_ message: String) { XCTFail("the core stopped: \(message)") }
}

/// Answers every HTTP request with 100 000 bytes.
final class TestServer {
    static let bodySize = 100_000
    private let listener = try! NWListener(using: .tcp, on: .any)
    var port: UInt16 { listener.port!.rawValue }

    init() {
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { _, _, _, _ in
                let head = "HTTP/1.1 200 OK\r\nContent-Length: \(Self.bodySize)\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(head.utf8) + Data(count: Self.bodySize), completion: .contentProcessed { _ in
                    connection.cancel()
                })
            }
        }
        listener.start(queue: .global())
        ready.wait()
    }
}

/// Occupies a port on 127.0.0.1 until the process ends.
func busyPort() -> UInt16 {
    let fd = socket(AF_INET, SOCK_STREAM, 0)
    var address = sockaddr_in()
    address.sin_family = sa_family_t(AF_INET)
    address.sin_addr.s_addr = inet_addr("127.0.0.1")
    var length = socklen_t(MemoryLayout<sockaddr_in>.size)
    return withUnsafeMutablePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            bind(fd, $0, length) == 0 && listen(fd, 1) == 0 && getsockname(fd, $0, &length) == 0
        }
    } ? UInt16(bigEndian: address.sin_port) : 0
}

extension XCTestCase {
    /// Downloads from `server` through a local HTTP proxy.
    func fetch(_ server: TestServer, proxyPort: Int) throws -> Int {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [
            "HTTPEnable": 1, "HTTPProxy": "127.0.0.1", "HTTPPort": proxyPort,
        ]
        let done = expectation(description: "response")
        var size = -1
        var failure: Error?
        // Not a loopback name, so that the system does not bypass the proxy.
        let url = URL(string: "http://localtest.invalid:\(server.port)/")!
        URLSession(configuration: configuration).dataTask(with: url) { data, _, error in
            size = data?.count ?? -1
            failure = error
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 15)
        if let failure { throw failure }
        return size
    }

    func eventually(_ timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return condition()
    }
}
