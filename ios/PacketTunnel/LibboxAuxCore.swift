// Optional. Add this file and LibboxPlatform.swift to the app (Runner) target,
// link Libbox.xcframework there without embedding it, and register the core in
// AppDelegate before the plugins:
//
//     V2rayBoxPlugin.auxCore = LibboxAuxCore()
//
// It gives the app real-delay ping and config validation with sing-box, for
// about 80 MB of app size.

import Foundation
import Libbox
import v2ray_box

final class LibboxAuxCore: V2rayBoxAuxCore {
    private var server: LibboxCommandServer?
    private lazy var setupError: NSError? = {
        // Away from the App Group, where the tunnel's libbox keeps its socket
        // and cache.
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("v2ray_box")
        let options = LibboxSetupOptions()
        options.basePath = base.path
        options.workingPath = base.path
        options.tempPath = FileManager.default.temporaryDirectory.path
        options.crashReportSource = "Application"
        var error: NSError?
        LibboxSetup(options, &error)
        return error
    }()

    var version: String { LibboxVersion() }

    func validate(_ config: String) -> String {
        var error: NSError?
        LibboxCheckConfig(config, &error)
        return error?.localizedDescription ?? ""
    }

    func start(_ config: String) throws {
        if let setupError { throw setupError }
        let platform = LibboxPlatform()
        var error: NSError?
        guard let server = LibboxNewCommandServer(platform, platform, &error) else {
            throw error ?? NSError(domain: "v2ray_box", code: -1)
        }
        // `start()` would only open the command socket, which nothing uses.
        do {
            try server.startOrReloadService(config, options: LibboxOverrideOptions())
        } catch {
            server.close()
            throw error
        }
        self.server = server
    }

    func stop() {
        try? server?.closeService()
        server?.close()
        server = nil
    }
}
