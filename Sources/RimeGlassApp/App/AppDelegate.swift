import Cocoa
import RimeGlassBridge
import RimeGlassCore
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "dev.rimeglass.inputmethod.RimeGlass", category: "AppDelegate")

    private(set) var frontendConfig: FrontendConfig = .default
    private let configStore = FrontendConfigStore()

    static var sharedSupportURL: URL {
        if let url = Bundle.main.sharedSupportURL {
            return url
        }
        return appSupportRoot.appendingPathComponent("SharedSupport", isDirectory: true)
    }

    static var appSupportRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("RimeGlass", isDirectory: true)
    }

    static var rimeUserDataDir: URL {
        appSupportRoot.appendingPathComponent("Rime", isDirectory: true)
    }

    static var logsDir: URL {
        appSupportRoot.appendingPathComponent("Logs", isDirectory: true)
    }

    static var configURL: URL {
        appSupportRoot.appendingPathComponent("config.json", isDirectory: false)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        frontendConfig = configStore.load(from: Self.configURL)
        bootstrapDirectoriesIfNeeded()

        do {
            try RimeEngine.shared.start(
                sharedDataDir: Self.sharedSupportURL,
                userDataDir: Self.rimeUserDataDir,
                logDir: Self.logsDir
            )
        } catch {
            logger.error("Failed to start RimeEngine: \(error.localizedDescription)")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        RimeEngine.shared.shutdown()
    }

    func saveFrontendConfig(_ config: FrontendConfig) {
        frontendConfig = config
        do {
            try configStore.save(config, to: Self.configURL)
        } catch {
            logger.error("Failed to persist config.json: \(error.localizedDescription)")
        }
    }

    private func bootstrapDirectoriesIfNeeded() {
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.appSupportRoot, withIntermediateDirectories: true)
        try? fm.createDirectory(at: Self.rimeUserDataDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: Self.logsDir, withIntermediateDirectories: true)

        if !fm.fileExists(atPath: Self.configURL.path) {
            try? configStore.save(.default, to: Self.configURL)
        }
    }
}
