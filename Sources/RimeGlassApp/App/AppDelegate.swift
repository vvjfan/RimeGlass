import Cocoa
import Observation
import RimeGlassBridge
import RimeGlassCore
import os

extension Notification.Name {
    static let rimeGlassConfigDidChange = Notification.Name("dev.rimeglass.configDidChange")
    static let rimeGlassStatusHUD = Notification.Name("dev.rimeglass.statusHUD")
}

@MainActor
@Observable
final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: AppDelegate?

    @ObservationIgnored private let logger = Logger(subsystem: "dev.rimeglass.inputmethod.RimeGlass", category: "AppDelegate")
    @ObservationIgnored private let configStore = FrontendConfigStore()

    private(set) var frontendConfig: FrontendConfig = .default
    @ObservationIgnored let modelDownloadManager: ModelDownloadManager
    @ObservationIgnored let syncManager: RimeSyncManager
    @ObservationIgnored let updateService: AppUpdateService

    nonisolated static var sharedSupportURL: URL {
        if let url = Bundle.main.sharedSupportURL {
            return url
        }
        return appSupportRoot.appendingPathComponent("SharedSupport", isDirectory: true)
    }

    nonisolated static var appSupportRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("RimeGlass", isDirectory: true)
    }

    nonisolated static var rimeUserDataDir: URL {
        appSupportRoot.appendingPathComponent("Rime", isDirectory: true)
    }

    nonisolated static var logsDir: URL {
        appSupportRoot.appendingPathComponent("Logs", isDirectory: true)
    }

    nonisolated static var configURL: URL {
        appSupportRoot.appendingPathComponent("config.json", isDirectory: false)
    }

    override init() {
        let userDir = Self.rimeUserDataDir
        let (manager, sync, updater) = MainActor.assumeIsolated {
            (
                ModelDownloadManager(userDataDir: userDir, manifestURL: nil),
                RimeSyncManager(userDataDir: userDir),
                AppUpdateService()
            )
        }
        self.modelDownloadManager = manager
        self.syncManager = sync
        self.updateService = updater
        super.init()
        nonisolated(unsafe) let instance = self
        MainActor.assumeIsolated {
            Self.shared = instance
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        frontendConfig = configStore.load(from: Self.configURL)
        bootstrapDirectoriesIfNeeded()
        RimeBootstrapService.bootstrapIfNeeded(
            sharedSupportURL: Self.sharedSupportURL,
            userDataDir: Self.rimeUserDataDir
        )

        RimeEngine.shared.onNotification = { event in
            let hudPayload: (badge: String, message: String)?
            switch event {
            case .deployStarted:
                hudPayload = ("↻", "正在部署词库…")
            case .deploySucceeded:
                hudPayload = ("✓", "词库部署完成")
            case .deployFailed:
                hudPayload = ("!", "词库部署失败")
            case .schemaChanged, .optionChanged:
                hudPayload = nil
            }
            guard let hudPayload else { return }
            Task { @MainActor in
                NotificationCenter.default.post(
                    name: .rimeGlassStatusHUD,
                    object: nil,
                    userInfo: [
                        "badge": hudPayload.badge,
                        "message": hudPayload.message
                    ]
                )
            }
        }

        do {
            try RimeEngine.shared.start(
                sharedDataDir: Self.sharedSupportURL,
                userDataDir: Self.rimeUserDataDir,
                logDir: Self.logsDir
            )
            modelDownloadManager.refreshInstalledStates()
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
        NotificationCenter.default.post(name: .rimeGlassConfigDidChange, object: self)
    }

    func updateFrontendConfig(_ mutate: (inout FrontendConfig) -> Void) {
        var updated = frontendConfig
        mutate(&updated)
        saveFrontendConfig(updated)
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
