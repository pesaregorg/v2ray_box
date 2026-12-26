import Foundation

/// A core inside the app process, used for `validate_config` and `start_aux`.
///
/// The plugin links no core. An app that links `Libbox.xcframework` adds the
/// shipped `LibboxAuxCore.swift` to its Runner target and registers it before
/// the plugins: `V2rayBoxPlugin.auxCore = LibboxAuxCore()`. Without it the two
/// methods report `unsupported`.
///
/// All calls arrive on one background queue.
public protocol V2rayBoxAuxCore: AnyObject {
    var version: String { get }

    /// An empty string when `config` is valid, else the core's error.
    func validate(_ config: String) -> String

    func start(_ config: String) throws
    func stop()
}

/// The single auxiliary slot of section 4.3 of the contract. Main queue only.
final class AuxSlot {
    static let lifetime: TimeInterval = 120

    let core: V2rayBoxAuxCore
    private let queue = DispatchQueue(label: "v2ray_box.aux")
    private var handle: Int?
    private var lastHandle = 0

    init(core: V2rayBoxAuxCore) {
        self.core = core
    }

    func validate(_ config: String, completion: @escaping (String) -> Void) {
        queue.async { [core] in
            let error = core.validate(config)
            DispatchQueue.main.async { completion(error) }
        }
    }

    func start(_ config: String, completion: @escaping (Result<Int, PluginError>) -> Void) {
        guard handle == nil else {
            completion(.failure(PluginError("busy", "An auxiliary core is already running")))
            return
        }
        lastHandle += 1
        let handle = lastHandle
        self.handle = handle
        queue.async { [core] in
            let result = Result { try core.start(config) }
            DispatchQueue.main.async {
                switch result {
                case .success:
                    DispatchQueue.main.asyncAfter(deadline: .now() + Self.lifetime) { [weak self] in
                        self?.stop(handle) {}
                    }
                    completion(.success(handle))
                case let .failure(error):
                    if self.handle == handle { self.handle = nil }
                    completion(.failure(PluginError("start_failed", error.localizedDescription)))
                }
            }
        }
    }

    /// Stops the instance `handle` names; nil stops whatever runs. A handle
    /// that is no longer current is ignored.
    func stop(_ handle: Int?, completion: @escaping () -> Void) {
        guard let current = self.handle, handle == nil || handle == current else {
            completion()
            return
        }
        queue.async { [core] in
            core.stop()
            DispatchQueue.main.async {
                if self.handle == current { self.handle = nil }
                completion()
            }
        }
    }
}
