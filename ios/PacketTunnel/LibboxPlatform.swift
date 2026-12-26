// What libbox 1.14 asks of its host. Used by the sing-box tunnel extension and,
// optionally, by the app target (LibboxAuxCore.swift).

import Foundation
import Libbox
import Network
import NetworkExtension

/// The defaults suit the auxiliary core in the app; the tunnel sets the hooks.
final class LibboxPlatform: NSObject, LibboxPlatformInterfaceProtocol, LibboxCommandServerHandlerProtocol {
    /// Creates the tunnel and returns its descriptor.
    var openTunnel: ((LibboxTunOptionsProtocol) throws -> Int32)?
    /// Called when the core asks to be stopped.
    var onStop: () -> Void = {}
    var isNetworkExtension = false
    var coversAllNetworks = false

    private static func unsupported(_ what: String = #function) -> NSError {
        NSError(domain: "v2ray_box", code: -1, userInfo: [NSLocalizedDescriptionKey: "\(what) is not supported"])
    }

    // MARK: tunnel

    func openTun(_ options: LibboxTunOptionsProtocol?, ret0_: UnsafeMutablePointer<Int32>?) throws {
        guard let options, let ret0_, let openTunnel else { throw Self.unsupported("A tunnel") }
        ret0_.pointee = try openTunnel(options)
    }

    func underNetworkExtension() -> Bool { isNetworkExtension }
    func includeAllNetworks() -> Bool { coversAllNetworks }
    func registerMyInterface(_: String?) {}
    func clearDNSCache() {}

    // MARK: network interfaces

    private var monitor: NWPathMonitor?
    private var lastInterface: String?

    func usePlatformAutoDetectControl() -> Bool { false }
    func autoDetectControl(_: Int32) throws {}

    func startDefaultInterfaceMonitor(_ listener: LibboxInterfaceUpdateListenerProtocol?) throws {
        guard let listener else { return }
        let monitor = NWPathMonitor()
        self.monitor = monitor
        let firstUpdate = DispatchSemaphore(value: 0)
        monitor.pathUpdateHandler = { [weak self] path in
            self?.report(path, to: listener)
            firstUpdate.signal()
        }
        monitor.start(queue: DispatchQueue(label: "v2ray_box.libbox.path"))
        firstUpdate.wait()
    }

    private func report(_ path: Network.NWPath, to listener: LibboxInterfaceUpdateListenerProtocol) {
        listener.updateNetworkPath("\(path)")
        let interface = path.status == .unsatisfied ? nil : Self.physicalInterfaces(of: path).first
        let key = interface.map { "\($0.name)#\($0.index) \(path.isExpensive) \(path.isConstrained)" } ?? ""
        guard key != lastInterface else { return }
        lastInterface = key
        listener.updateDefaultInterface(
            interface?.name ?? "",
            interfaceIndex: Int32(interface?.index ?? -1),
            isExpensive: path.isExpensive,
            isConstrained: path.isConstrained
        )
    }

    /// Without the utun of a running tunnel, so that the auxiliary core
    /// measures the server itself and not the way through the tunnel. A path
    /// that lists nothing else (the simulator on a Mac with a VPN) is used as is.
    private static func physicalInterfaces(of path: Network.NWPath) -> [NWInterface] {
        let physical = path.availableInterfaces.filter { !$0.name.hasPrefix("utun") }
        return physical.isEmpty ? path.availableInterfaces : physical
    }

    func closeDefaultInterfaceMonitor(_: LibboxInterfaceUpdateListenerProtocol?) throws {
        monitor?.cancel()
        monitor = nil
        lastInterface = nil
    }

    func getInterfaces() throws -> LibboxNetworkInterfaceIteratorProtocol {
        guard let path = monitor?.currentPath, path.status != .unsatisfied else { return InterfaceIterator([]) }
        return InterfaceIterator(Self.physicalInterfaces(of: path).map { interface in
            let result = LibboxNetworkInterface()
            result.name = interface.name
            result.index = Int32(interface.index)
            switch interface.type {
            case .wifi: result.type = LibboxInterfaceTypeWIFI
            case .cellular: result.type = LibboxInterfaceTypeCellular
            case .wiredEthernet: result.type = LibboxInterfaceTypeEthernet
            default: result.type = LibboxInterfaceTypeOther
            }
            return result
        })
    }

    private final class InterfaceIterator: NSObject, LibboxNetworkInterfaceIteratorProtocol {
        private var rest: ArraySlice<LibboxNetworkInterface>
        init(_ interfaces: [LibboxNetworkInterface]) { rest = interfaces[...] }
        func hasNext() -> Bool { !rest.isEmpty }
        func next() -> LibboxNetworkInterface? { rest.popFirst() }
    }

    // MARK: command server

    func serviceStop() throws { onStop() }
    func serviceReload() throws { throw Self.unsupported() }
    func getSystemProxyStatus() throws -> LibboxSystemProxyStatus { LibboxSystemProxyStatus() }
    func setSystemProxyEnabled(_: Bool) throws {}
    func triggerNativeCrash() throws { throw Self.unsupported() }
    func writeDebugMessage(_: String?) {}
    func connectSSHAgent(_: UnsafeMutablePointer<Int32>?) throws { throw Self.unsupported() }

    // MARK: features the plugin does not offer

    func localDNSTransport() -> LibboxLocalDNSTransportProtocol? { nil }
    func underAppStore() -> Bool { true }
    func readWIFIState() -> LibboxWIFIState? { nil }
    func findConnectionOwner(
        _: Int32, sourceAddress _: String?, sourcePort _: Int32, destinationAddress _: String?, destinationPort _: Int32
    ) throws -> LibboxConnectionOwner { throw Self.unsupported() }
    func send(_: LibboxNotification?) throws {}
    func cancelNotification(_: String?, typeID _: Int32) throws {}
    func startNeighborMonitor(_: LibboxNeighborUpdateListenerProtocol?) throws {}
    func closeNeighborMonitor(_: LibboxNeighborUpdateListenerProtocol?) throws {}
    func tailscaleHostname() -> String { "" }
    func usePlatformShell() -> Bool { false }
    func checkPlatformShell() throws { throw Self.unsupported() }
    func openShellSession(
        _: LibboxPlatformUser?, command _: String?, environ _: LibboxStringIteratorProtocol?, term _: String?, rows _: Int32, cols _: Int32
    ) throws -> LibboxShellSessionProtocol { throw Self.unsupported() }
    func lookupUser(_: String?) throws -> LibboxPlatformUser { throw Self.unsupported() }
    func lookupSFTPServer(_ error: NSErrorPointer) -> String {
        error?.pointee = Self.unsupported()
        return ""
    }
    func readSystemSSHHostKey(_ error: NSErrorPointer) -> String {
        error?.pointee = Self.unsupported()
        return ""
    }
    func usePlatformBridge() -> Bool { false }
    func createBridge(_: LibboxBridgeOptions?) throws -> LibboxBridgeSessionProtocol { throw Self.unsupported() }
}
