import Foundation

public struct FrontendConfig: Codable, Sendable, Equatable {
    public var schemaVersion: Int
    public var appearance: AppearanceConfiguration
    public var appRules: [AppRule]
    public var leftShiftAction: ShiftTapAction
    public var rightShiftAction: ShiftTapAction
    public var capsLockSync: Bool
    public var vimEscAutoAscii: Bool
    public var autoSpaceEnabled: Bool
    public var statusHudEnabled: Bool
    public var springMotionEnabled: Bool
    public var syncDirectoryPath: String?

    public static let currentSchemaVersion = 1

    public static let `default` = FrontendConfig(
        schemaVersion: currentSchemaVersion,
        appearance: .default,
        appRules: AppRuleEngine.defaultRules,
        leftShiftAction: .commitCode,
        rightShiftAction: .commitText,
        capsLockSync: true,
        vimEscAutoAscii: true,
        autoSpaceEnabled: true,
        statusHudEnabled: true,
        springMotionEnabled: true,
        syncDirectoryPath: nil
    )

    public init(
        schemaVersion: Int = FrontendConfig.currentSchemaVersion,
        appearance: AppearanceConfiguration = .default,
        appRules: [AppRule] = AppRuleEngine.defaultRules,
        leftShiftAction: ShiftTapAction = .commitCode,
        rightShiftAction: ShiftTapAction = .commitText,
        capsLockSync: Bool = true,
        vimEscAutoAscii: Bool = true,
        autoSpaceEnabled: Bool = true,
        statusHudEnabled: Bool = true,
        springMotionEnabled: Bool = true,
        syncDirectoryPath: String? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.appearance = appearance
        self.appRules = appRules
        self.leftShiftAction = leftShiftAction
        self.rightShiftAction = rightShiftAction
        self.capsLockSync = capsLockSync
        self.vimEscAutoAscii = vimEscAutoAscii
        self.autoSpaceEnabled = autoSpaceEnabled
        self.statusHudEnabled = statusHudEnabled
        self.springMotionEnabled = springMotionEnabled
        self.syncDirectoryPath = syncDirectoryPath
    }
}

public struct FrontendConfigStore: Sendable {
    public init() {}

    public func load(from url: URL) -> FrontendConfig {
        guard let data = try? Data(contentsOf: url) else {
            return .default
        }
        let decoder = JSONDecoder()
        return (try? decoder.decode(FrontendConfig.self, from: data)) ?? .default
    }

    public func save(_ config: FrontendConfig, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: url, options: .atomic)
    }
}
