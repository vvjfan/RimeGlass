import Foundation

public struct AppRule: Codable, Sendable, Equatable, Identifiable {
    public var id: String { bundleIdentifier }
    public var bundleIdentifier: String
    public var displayName: String
    public var initialAsciiMode: Bool
    public var preeditOverride: PreeditDisplayMode?
    public var autoSpaceEnabled: Bool
    public var vimEscAutoAscii: Bool

    public init(
        bundleIdentifier: String,
        displayName: String,
        initialAsciiMode: Bool,
        preeditOverride: PreeditDisplayMode? = nil,
        autoSpaceEnabled: Bool = true,
        vimEscAutoAscii: Bool = true
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.initialAsciiMode = initialAsciiMode
        self.preeditOverride = preeditOverride
        self.autoSpaceEnabled = autoSpaceEnabled
        self.vimEscAutoAscii = vimEscAutoAscii
    }
}

public struct EffectiveAppPolicy: Sendable, Equatable {
    public let initialAsciiMode: Bool
    public let preeditMode: PreeditDisplayMode
    public let autoSpaceEnabled: Bool
    public let vimEscAutoAscii: Bool

    public init(
        initialAsciiMode: Bool,
        preeditMode: PreeditDisplayMode,
        autoSpaceEnabled: Bool,
        vimEscAutoAscii: Bool
    ) {
        self.initialAsciiMode = initialAsciiMode
        self.preeditMode = preeditMode
        self.autoSpaceEnabled = autoSpaceEnabled
        self.vimEscAutoAscii = vimEscAutoAscii
    }
}

public struct AppRuleEngine: Sendable {
    public static let defaultRules: [AppRule] = [
        AppRule(bundleIdentifier: "com.apple.Terminal", displayName: "Terminal", initialAsciiMode: true, preeditOverride: .panel, autoSpaceEnabled: false, vimEscAutoAscii: true),
        AppRule(bundleIdentifier: "com.mitchellh.ghostty", displayName: "Ghostty", initialAsciiMode: true, preeditOverride: .panel, autoSpaceEnabled: false, vimEscAutoAscii: true),
        AppRule(bundleIdentifier: "com.googlecode.iterm2", displayName: "iTerm2", initialAsciiMode: true, preeditOverride: .panel, autoSpaceEnabled: false, vimEscAutoAscii: true),
        AppRule(bundleIdentifier: "dev.warp.Warp-Stable", displayName: "Warp", initialAsciiMode: true, preeditOverride: .panel, autoSpaceEnabled: false, vimEscAutoAscii: true),
        AppRule(bundleIdentifier: "org.alacritty", displayName: "Alacritty", initialAsciiMode: true, preeditOverride: .panel, autoSpaceEnabled: false, vimEscAutoAscii: true),
        AppRule(bundleIdentifier: "net.kovidgoyal.kitty", displayName: "Kitty", initialAsciiMode: true, preeditOverride: .panel, autoSpaceEnabled: false, vimEscAutoAscii: true),
        AppRule(bundleIdentifier: "com.apple.dt.Xcode", displayName: "Xcode", initialAsciiMode: true, preeditOverride: nil, autoSpaceEnabled: false, vimEscAutoAscii: true),
        AppRule(bundleIdentifier: "com.microsoft.VSCode", displayName: "VS Code", initialAsciiMode: true, preeditOverride: nil, autoSpaceEnabled: false, vimEscAutoAscii: true),
        AppRule(bundleIdentifier: "com.todesktop.230313mzl4w4u92", displayName: "Cursor", initialAsciiMode: true, preeditOverride: nil, autoSpaceEnabled: false, vimEscAutoAscii: true),
        AppRule(bundleIdentifier: "dev.zed.Zed", displayName: "Zed", initialAsciiMode: true, preeditOverride: nil, autoSpaceEnabled: false, vimEscAutoAscii: true),
        AppRule(bundleIdentifier: "com.raycast.macos", displayName: "Raycast", initialAsciiMode: true, preeditOverride: nil, autoSpaceEnabled: false, vimEscAutoAscii: true),
        AppRule(bundleIdentifier: "com.apple.Spotlight", displayName: "Spotlight", initialAsciiMode: true, preeditOverride: nil, autoSpaceEnabled: false, vimEscAutoAscii: true)
    ]

    private let rulesByBundleID: [String: AppRule]

    public init(rules: [AppRule] = AppRuleEngine.defaultRules) {
        var dict: [String: AppRule] = [:]
        for rule in rules {
            dict[rule.bundleIdentifier.lowercased()] = rule
        }
        self.rulesByBundleID = dict
    }

    public func policy(
        for bundleIdentifier: String?,
        globalPreeditMode: PreeditDisplayMode,
        globalAutoSpace: Bool,
        globalVimEscAutoAscii: Bool
    ) -> EffectiveAppPolicy {
        guard let bundleIdentifier,
              let matched = rulesByBundleID[bundleIdentifier.lowercased()] else {
            return EffectiveAppPolicy(
                initialAsciiMode: false,
                preeditMode: globalPreeditMode,
                autoSpaceEnabled: globalAutoSpace,
                vimEscAutoAscii: globalVimEscAutoAscii
            )
        }

        return EffectiveAppPolicy(
            initialAsciiMode: matched.initialAsciiMode,
            preeditMode: matched.preeditOverride ?? globalPreeditMode,
            autoSpaceEnabled: globalAutoSpace && matched.autoSpaceEnabled,
            vimEscAutoAscii: globalVimEscAutoAscii && matched.vimEscAutoAscii
        )
    }
}
