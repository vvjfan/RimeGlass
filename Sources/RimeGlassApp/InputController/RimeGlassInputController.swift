import Carbon
import Cocoa
import InputMethodKit
import RimeGlassBridge
import RimeGlassCore

private final class WeakControllerRef: @unchecked Sendable {
    weak var value: RimeGlassInputController?

    init(_ value: RimeGlassInputController) {
        self.value = value
    }
}

private final class ConfigObserverTokenBox: @unchecked Sendable {
    var token: NSObjectProtocol?

    deinit {
        if let token {
            NotificationCenter.default.removeObserver(token)
        }
    }
}

private final class ActiveControllerEpoch: @unchecked Sendable {
    static let shared = ActiveControllerEpoch()

    private let lock = NSLock()
    private var current: UInt64 = 0

    func next() -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        current &+= 1
        return current
    }

    func isCurrent(_ epoch: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return current == epoch
    }
}

final class RimeGlassInputController: IMKInputController {
    private static let configDidChangeNotification = Notification.Name("dev.rimeglass.configDidChange")
    private static let autoSpacerFallbackWindow: TimeInterval = 2.0
    private static let autoSpacerFallbackMaxLength = 16

    private var sessionId: RimeGlassSessionId = 0
    private var activationEpoch: UInt64 = 0
    private var currentBundleID: String?
    private var tapDetector = ModifierTapDetector()
    private var cachedCaretRect: NSRect = .zero
    private var hasMarkedText: Bool = false
    private weak var lastClientRef: AnyObject?
    private var asciiModeBeforeCapsLock: Bool?
    private var highlightedGridIndex: Int?
    private var configObserverBox: ConfigObserverTokenBox?

    private var autoSpacerFallbackBuffer: String = ""
    private var autoSpacerFallbackTimestamp: TimeInterval = 0

    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask([.keyDown, .flagsChanged]).rawValue)
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)

        let epoch = ActiveControllerEpoch.shared.next()
        activationEpoch = epoch

        let client = (sender as? IMKTextInput) ?? self.client()
        lastClientRef = client as AnyObject?
        let bundleID = client?.bundleIdentifier()
        if bundleID != currentBundleID {
            cachedCaretRect = .zero
        }
        currentBundleID = bundleID
        clearAutoSpacerFallback()
        tapDetector = ModifierTapDetector()
        highlightedGridIndex = nil

        installConfigObserverIfNeeded()
        ensureSession()

        let weakRef = WeakControllerRef(self)
        let expectedEpoch = epoch
        let (config, policy, isCapsLockOn) = MainActor.assumeIsolated { () -> (FrontendConfig, EffectiveAppPolicy, Bool) in
            let cfg = Self.currentFrontendConfig()
            let pol = AppRuleEngine(rules: cfg.appRules).policy(
                for: bundleID,
                globalPreeditMode: cfg.appearance.preeditMode,
                globalAutoSpace: cfg.autoSpaceEnabled,
                globalVimEscAutoAscii: cfg.vimEscAutoAscii
            )

            let panel = CandidatePanelController.shared
            panel.setExpandedGrid(false)
            panel.onSelectCandidate = { index in
                weakRef.value?.handlePanelSelectCandidate(index: index, expectedEpoch: expectedEpoch)
            }
            panel.onHighlightCandidate = { index in
                weakRef.value?.handlePanelHighlightCandidate(index: index, expectedEpoch: expectedEpoch)
            }
            panel.onDeleteCandidate = { index in
                weakRef.value?.handlePanelDeleteCandidate(index: index, expectedEpoch: expectedEpoch)
            }
            panel.onChangePage = { backward in
                weakRef.value?.handlePanelChangePage(backward: backward, expectedEpoch: expectedEpoch)
            }
            panel.onRequestMoreCandidates = { fromIndex, limit in
                weakRef.value?.handlePanelRequestMoreCandidates(
                    fromIndex: fromIndex,
                    limit: limit,
                    expectedEpoch: expectedEpoch
                ) ?? []
            }
            return (cfg, pol, NSEvent.modifierFlags.contains(.capsLock))
        }

        if sessionId != 0 {
            if config.capsLockSync && isCapsLockOn {
                asciiModeBeforeCapsLock = policy.initialAsciiMode
                RimeEngine.shared.setOption(sessionId: sessionId, name: "ascii_mode", value: true)
            } else {
                asciiModeBeforeCapsLock = nil
                RimeEngine.shared.setOption(sessionId: sessionId, name: "ascii_mode", value: policy.initialAsciiMode)
            }
        }
    }

    override func deactivateServer(_ sender: Any!) {
        let expectedEpoch = activationEpoch
        let isStillCurrent = ActiveControllerEpoch.shared.isCurrent(expectedEpoch)
        commitCompositionInternal(sender, allowHidePanel: isStillCurrent)

        clearAutoSpacerFallback()
        tapDetector = ModifierTapDetector()
        highlightedGridIndex = nil
        lastClientRef = nil

        let shouldHide = ActiveControllerEpoch.shared.isCurrent(expectedEpoch)
        MainActor.assumeIsolated {
            if shouldHide {
                let panel = CandidatePanelController.shared
                panel.hide()
                panel.onSelectCandidate = nil
                panel.onHighlightCandidate = nil
                panel.onDeleteCandidate = nil
                panel.onChangePage = nil
                panel.onRequestMoreCandidates = nil
            }
        }
        super.deactivateServer(sender)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, let client = (sender as? IMKTextInput) ?? activeClient() else {
            return false
        }
        lastClientRef = client as AnyObject?

        // Pass keystrokes straight through while Rime deploys or syncs
        if RimeEngine.shared.isMaintenanceRunning {
            return false
        }

        if event.type == .flagsChanged {
            return handleFlagsChanged(event, client: client)
        }

        guard event.type == .keyDown else {
            return false
        }

        tapDetector.cancel()

        ensureSession()
        guard sessionId != 0 else { return false }

        let bundleID = currentBundleID
        let (config, policy, isExpandedGrid) = MainActor.assumeIsolated {
            let cfg = Self.currentFrontendConfig()
            let pol = AppRuleEngine(rules: cfg.appRules).policy(
                for: bundleID,
                globalPreeditMode: cfg.appearance.preeditMode,
                globalAutoSpace: cfg.autoSpaceEnabled,
                globalVimEscAutoAscii: cfg.vimEscAutoAscii
            )
            return (cfg, pol, CandidatePanelController.shared.isExpandedGrid)
        }

        guard let action = KeyEventTranslator.action(for: event) else {
            if KeyEventTranslator.invalidatesAutoSpacerBuffer(event) {
                clearAutoSpacerFallback()
            }
            return false
        }

        switch action {
        case .clearComposition:
            let snapshot = RimeEngine.shared.contextSnapshot(sessionId: sessionId)
            let isComposing = isSnapshotComposing(snapshot)
            clearAutoSpacerFallback()
            if isComposing {
                clearActiveComposition(client: client)
                return true
            }
            return false

        case .key(let keycode, let modifiers):
            let currentSnapshot = RimeEngine.shared.contextSnapshot(sessionId: sessionId)
            let hasCandidates = !(currentSnapshot?.candidates.isEmpty ?? true)
            let hasStandardModifier = (modifiers & 0x000d) != 0 // shift | control | option

            // Expandable Multi-Row Grid keyboard control
            if isExpandedGrid && hasCandidates && !hasStandardModifier {
                switch keycode {
                case 0xff1b: // Escape collapses grid without dropping composition
                    highlightedGridIndex = nil
                    MainActor.assumeIsolated {
                        CandidatePanelController.shared.setExpandedGrid(false)
                    }
                    return true

                case 0xff09: // Tab collapses expanded grid back to horizontal bar
                    highlightedGridIndex = nil
                    MainActor.assumeIsolated {
                        CandidatePanelController.shared.toggleExpandedGrid()
                    }
                    return true

                case 0xff51, 0xff52, 0xff53, 0xff54: // Left, Up, Right, Down
                    let (deltaRow, deltaCol): (Int, Int) = switch keycode {
                    case 0xff51: (0, -1)
                    case 0xff53: (0, 1)
                    case 0xff52: (-1, 0)
                    case 0xff54: (1, 0)
                    default: (0, 0)
                    }
                    let result = MainActor.assumeIsolated { () -> (newIndex: Int?, stillExpanded: Bool) in
                        let panel = CandidatePanelController.shared
                        let idx = panel.moveGridSelection(deltaRow: deltaRow, deltaCol: deltaCol)
                        return (idx, panel.isExpandedGrid)
                    }
                    if let newIndex = result.newIndex {
                        _ = RimeEngine.shared.highlightCandidate(sessionId: sessionId, index: newIndex)
                        highlightedGridIndex = newIndex
                    } else if !result.stillExpanded {
                        highlightedGridIndex = nil
                    }
                    return true

                case 0x0020, 0xff0d: // Space / Return commits highlighted candidate in grid
                    let panelSelectedIndex = MainActor.assumeIsolated {
                        CandidatePanelController.shared.moveGridSelection(deltaRow: 0, deltaCol: 0)
                    }
                    let fallbackIndex: Int? = {
                        guard let snap = currentSnapshot, !snap.candidates.isEmpty else { return nil }
                        let clamped = max(0, min(snap.highlightedIndexOnPage, snap.candidates.count - 1))
                        return snap.candidates[clamped].index
                    }()
                    if let targetIndex = panelSelectedIndex ?? highlightedGridIndex ?? fallbackIndex {
                        _ = RimeEngine.shared.selectCandidate(sessionId: sessionId, index: targetIndex)
                        if let commitText = RimeEngine.shared.consumeCommit(sessionId: sessionId) {
                            insertWithAutoSpacer(commitText, client: client, config: config, policy: policy)
                        }
                        let remaining = RimeEngine.shared.contextSnapshot(sessionId: sessionId)
                        let keepsPanelVisible = remaining.map {
                            !$0.candidates.isEmpty || (policy.preeditMode == .panel && !$0.preedit.isEmpty)
                        } ?? false
                        if keepsPanelVisible {
                            MainActor.assumeIsolated {
                                CandidatePanelController.shared.setExpandedGrid(false)
                            }
                        }
                        highlightedGridIndex = nil
                        refreshUI(client: client, config: config, policy: policy)
                        return true
                    }

                default:
                    break
                }
            }

            // Tab expands multi-row grid when composing in horizontal mode
            if !isExpandedGrid,
               config.appearance.layoutMode == .horizontal,
               hasCandidates,
               keycode == 0xff09,
               !hasStandardModifier {
                if let snap = currentSnapshot, !snap.candidates.isEmpty {
                    let clamped = max(0, min(snap.highlightedIndexOnPage, snap.candidates.count - 1))
                    highlightedGridIndex = snap.candidates[clamped].index
                }
                MainActor.assumeIsolated {
                    CandidatePanelController.shared.toggleExpandedGrid()
                }
                return true
            }

            // Vim Esc auto-ASCII when not in expanded grid
            if !isExpandedGrid,
               policy.vimEscAutoAscii,
               keycode == 0xff1b,
               !hasStandardModifier {
                let wasComposing = isSnapshotComposing(currentSnapshot)
                let wasAscii = RimeEngine.shared.getOption(sessionId: sessionId, name: "ascii_mode")
                if wasComposing {
                    clearActiveComposition(client: client)
                }
                clearAutoSpacerFallback()
                if wasComposing || !wasAscii {
                    RimeEngine.shared.setOption(sessionId: sessionId, name: "ascii_mode", value: true)
                    asciiModeBeforeCapsLock = nil
                    flashStatusHUD(
                        badge: "A",
                        message: "Vim Esc 已切英文",
                        client: client,
                        enabled: config.statusHudEnabled
                    )
                }
                return false
            }

            // Collapse expanded grid before opening Rime Switcher (Ctrl+` or F4)
            let isSwitcherShortcut = (keycode == 0x0060 && (modifiers & 0x0004) != 0) || keycode == 0xffc1
            if isExpandedGrid && isSwitcherShortcut {
                highlightedGridIndex = nil
                MainActor.assumeIsolated {
                    CandidatePanelController.shared.setExpandedGrid(false)
                }
            }

            let handled = RimeEngine.shared.processKey(
                sessionId: sessionId,
                keycode: keycode,
                modifiers: modifiers
            )

            if let commitText = RimeEngine.shared.consumeCommit(sessionId: sessionId) {
                insertWithAutoSpacer(commitText, client: client, config: config, policy: policy)
            }

            if !handled {
                if KeyEventTranslator.invalidatesAutoSpacerBuffer(event) {
                    clearAutoSpacerFallback()
                } else if policy.autoSpaceEnabled,
                          !IsSecureEventInputEnabled(),
                          (modifiers & (0x0004 | 0x0008)) == 0,
                          keycode >= 0x20 && keycode <= 0x7e,
                          let scalar = UnicodeScalar(UInt32(keycode)) {
                    appendAutoSpacerFallback(String(Character(scalar)))
                }
            }

            refreshUI(client: client, config: config, policy: policy)
            return handled
        }
    }

    override func commitComposition(_ sender: Any!) {
        let allowHidePanel = ActiveControllerEpoch.shared.isCurrent(activationEpoch)
        commitCompositionInternal(sender, allowHidePanel: allowHidePanel)
    }

    override func menu() -> NSMenu! {
        ensureSession()
        let schemas = RimeEngine.shared.schemaList()
        let currentSchemaId = sessionId != 0 ? RimeEngine.shared.currentSchemaId(sessionId: sessionId) : nil
        let isSimplified = sessionId != 0 ? RimeEngine.shared.getOption(sessionId: sessionId, name: "simplification") : false
        let isAsciiPunct = sessionId != 0 ? RimeEngine.shared.getOption(sessionId: sessionId, name: "ascii_punctuation") : false
        let isFullShape = sessionId != 0 ? RimeEngine.shared.getOption(sessionId: sessionId, name: "full_shape") : false
        let isEmoji = sessionId != 0 ? RimeEngine.shared.getOption(sessionId: sessionId, name: "emoji") : false
        let isPrediction = sessionId != 0 ? RimeEngine.shared.getOption(sessionId: sessionId, name: "prediction") : false

        nonisolated(unsafe) let targetSelf = self
        nonisolated(unsafe) var builtMenu: NSMenu!

        MainActor.assumeIsolated {
            let menu = NSMenu(title: "RimeGlass")

            if schemas.isEmpty {
                let emptyItem = NSMenuItem(title: "暂无可用输入方案", action: nil, keyEquivalent: "")
                emptyItem.isEnabled = false
                menu.addItem(emptyItem)
            } else {
                for schema in schemas {
                    let title = schema.name.isEmpty ? schema.id : schema.name
                    let item = NSMenuItem(
                        title: title,
                        action: #selector(selectSchemaMenuItem(_:)),
                        keyEquivalent: ""
                    )
                    item.target = targetSelf
                    item.representedObject = schema.id
                    item.state = (schema.id == currentSchemaId) ? .on : .off
                    menu.addItem(item)
                }
            }

            menu.addItem(NSMenuItem.separator())

            let toggles: [(title: String, option: String, enabled: Bool)] = [
                ("繁體输出", "simplification", isSimplified),
                ("西文标点", "ascii_punctuation", isAsciiPunct),
                ("全角字符", "full_shape", isFullShape),
                ("Emoji 提示", "emoji", isEmoji),
                ("词后联想", "prediction", isPrediction)
            ]
            for toggle in toggles {
                let item = NSMenuItem(
                    title: toggle.title,
                    action: #selector(toggleRimeOption(_:)),
                    keyEquivalent: ""
                )
                item.target = targetSelf
                item.representedObject = toggle.option
                item.state = toggle.enabled ? .on : .off
                menu.addItem(item)
            }

            menu.addItem(NSMenuItem.separator())

            let deployItem = NSMenuItem(
                title: "重新部署词库",
                action: #selector(triggerDeploy(_:)),
                keyEquivalent: ""
            )
            deployItem.target = targetSelf
            menu.addItem(deployItem)

            let syncItem = NSMenuItem(
                title: "同步用户词库",
                action: #selector(triggerSync(_:)),
                keyEquivalent: ""
            )
            syncItem.target = targetSelf
            menu.addItem(syncItem)

            let openDirItem = NSMenuItem(
                title: "打开 Rime 配置目录",
                action: #selector(openRimeUserDataDir(_:)),
                keyEquivalent: ""
            )
            openDirItem.target = targetSelf
            menu.addItem(openDirItem)

            menu.addItem(NSMenuItem.separator())

            let settingsItem = NSMenuItem(
                title: "RimeGlass 偏好设置…",
                action: #selector(openSettings(_:)),
                keyEquivalent: ""
            )
            settingsItem.target = targetSelf
            menu.addItem(settingsItem)

            builtMenu = menu
        }

        return builtMenu
    }

    @objc private func selectSchemaMenuItem(_ sender: Any?) {
        nonisolated(unsafe) let menuItem = sender as? NSMenuItem
        let selection = MainActor.assumeIsolated { () -> (id: String, title: String, hudEnabled: Bool)? in
            guard let menuItem, let schemaId = menuItem.representedObject as? String else {
                return nil
            }
            let hudEnabled = Self.currentFrontendConfig().statusHudEnabled
            return (schemaId, menuItem.title, hudEnabled)
        }
        guard let selection else { return }

        ensureSession()
        guard sessionId != 0 else { return }

        if let client = activeClient() {
            clearActiveComposition(client: client)
        } else {
            RimeEngine.shared.clearComposition(sessionId: sessionId)
        }

        if RimeEngine.shared.selectSchema(sessionId: sessionId, schemaId: selection.id) {
            flashStatusHUD(
                badge: "方案",
                message: selection.title,
                client: activeClient(),
                enabled: selection.hudEnabled
            )
        }
    }

    @objc private func toggleRimeOption(_ sender: Any?) {
        nonisolated(unsafe) let menuItem = sender as? NSMenuItem
        let request = MainActor.assumeIsolated { () -> (option: String, hudEnabled: Bool)? in
            guard let menuItem, let optionName = menuItem.representedObject as? String else {
                return nil
            }
            return (optionName, Self.currentFrontendConfig().statusHudEnabled)
        }
        guard let request else { return }

        ensureSession()
        guard sessionId != 0 else { return }

        let nextValue = !RimeEngine.shared.getOption(sessionId: sessionId, name: request.option)
        RimeEngine.shared.setOption(sessionId: sessionId, name: request.option, value: nextValue)

        let (badge, message): (String, String) = switch request.option {
        case "simplification":
            (nextValue ? "繁" : "简", nextValue ? "繁體输出" : "简体输出")
        case "ascii_punctuation":
            (nextValue ? ".," : "。，", nextValue ? "西文标点" : "中文标点")
        case "full_shape":
            (nextValue ? "全" : "半", nextValue ? "全角字符" : "半角字符")
        case "emoji":
            ("😊", nextValue ? "Emoji 提示已开" : "Emoji 提示已关")
        case "prediction":
            ("联", nextValue ? "词后联想已开" : "词后联想已关")
        default:
            ("状态", "\(request.option): \(nextValue ? "开" : "关")")
        }

        flashStatusHUD(
            badge: badge,
            message: message,
            client: activeClient(),
            enabled: request.hudEnabled
        )

        if let client = activeClient() {
            refreshUI(client: client)
        }
    }

    @objc private func triggerDeploy(_ sender: Any?) {
        RimeEngine.shared.deployWorkspaceAsync()
    }

    @objc private func triggerSync(_ sender: Any?) {
        MainActor.assumeIsolated {
            if let delegate = AppDelegate.shared ?? (NSApp.delegate as? AppDelegate) {
                delegate.syncManager.syncNow()
            } else {
                RimeEngine.shared.syncUserDataAsync()
            }
        }
    }

    @objc private func openRimeUserDataDir(_ sender: Any?) {
        MainActor.assumeIsolated {
            let dir = AppDelegate.rimeUserDataDir
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            _ = NSWorkspace.shared.open(dir)
        }
    }

    @objc private func openSettings(_ sender: Any?) {
        MainActor.assumeIsolated {
            SettingsWindowController.shared.show()
        }
    }

    // MARK: - Modifier Keys (Left/Right Shift Tap & CapsLock Sync)

    private func handleFlagsChanged(_ event: NSEvent, client: IMKTextInput) -> Bool {
        let bundleID = currentBundleID
        let (config, policy) = MainActor.assumeIsolated {
            let cfg = Self.currentFrontendConfig()
            let pol = AppRuleEngine(rules: cfg.appRules).policy(
                for: bundleID,
                globalPreeditMode: cfg.appearance.preeditMode,
                globalAutoSpace: cfg.autoSpaceEnabled,
                globalVimEscAutoAscii: cfg.vimEscAutoAscii
            )
            return (cfg, pol)
        }

        let flags = event.modifierFlags
        let keyCode = Int(event.keyCode)

        if keyCode == kVK_CapsLock {
            tapDetector.cancel()
            if config.capsLockSync {
                ensureSession()
                guard sessionId != 0 else { return false }

                let capsLockOn = flags.contains(.capsLock)
                if capsLockOn {
                    let currentAscii = RimeEngine.shared.getOption(sessionId: sessionId, name: "ascii_mode")
                    if asciiModeBeforeCapsLock == nil {
                        asciiModeBeforeCapsLock = currentAscii
                    }
                    let snapshot = RimeEngine.shared.contextSnapshot(sessionId: sessionId)
                    if isSnapshotComposing(snapshot) {
                        commitCompositionInternal(client, allowHidePanel: true)
                    }
                    RimeEngine.shared.setOption(sessionId: sessionId, name: "ascii_mode", value: true)
                    flashStatusHUD(
                        badge: "A",
                        message: "大写锁定 · 英文",
                        client: client,
                        enabled: config.statusHudEnabled
                    )
                } else {
                    let restoreAscii = asciiModeBeforeCapsLock ?? false
                    asciiModeBeforeCapsLock = nil
                    RimeEngine.shared.setOption(sessionId: sessionId, name: "ascii_mode", value: restoreAscii)
                    flashStatusHUD(
                        badge: restoreAscii ? "A" : "中",
                        message: restoreAscii ? "英文" : "中文",
                        client: client,
                        enabled: config.statusHudEnabled
                    )
                }
                refreshUI(client: client, config: config, policy: policy)
            }
            return false
        }

        let side: ShiftSide? = switch keyCode {
        case kVK_Shift: .left
        case kVK_RightShift: .right
        default: nil
        }

        guard let side else {
            // Non-Shift modifier changed -> invalidate any pending Shift tap
            tapDetector.cancel()
            return false
        }

        if !flags.intersection([.command, .control, .option]).isEmpty {
            tapDetector.cancel()
            return false
        }

        if flags.contains(.shift) {
            tapDetector.onShiftDown(side: side, at: event.timestamp)
            return false
        }

        guard let tappedSide = tapDetector.onShiftUp(side: side, at: event.timestamp) else {
            return false
        }

        ensureSession()
        guard sessionId != 0 else { return false }

        let action = (tappedSide == .left) ? config.leftShiftAction : config.rightShiftAction
        let currentAscii = RimeEngine.shared.getOption(sessionId: sessionId, name: "ascii_mode")
        let snapshot = RimeEngine.shared.contextSnapshot(sessionId: sessionId)
        let isComposing = isSnapshotComposing(snapshot)

        if isComposing {
            switch action {
            case .noop:
                return false

            case .clear:
                clearActiveComposition(client: client)
                clearAutoSpacerFallback()

            case .commitCode:
                _ = RimeEngine.shared.processKey(sessionId: sessionId, keycode: 0xff0d, modifiers: 0)
                if let rawCode = RimeEngine.shared.consumeCommit(sessionId: sessionId) {
                    insertWithAutoSpacer(rawCode, client: client, config: config, policy: policy)
                } else if let fallbackCode = snapshot?.preedit, !fallbackCode.isEmpty {
                    insertWithAutoSpacer(fallbackCode, client: client, config: config, policy: policy)
                }
                RimeEngine.shared.clearComposition(sessionId: sessionId)
                clearClientMarkedTextIfNeeded(client)
                highlightedGridIndex = nil
                MainActor.assumeIsolated {
                    CandidatePanelController.shared.hide()
                }

            case .commitText:
                _ = RimeEngine.shared.commitComposition(sessionId: sessionId)
                if let text = RimeEngine.shared.consumeCommit(sessionId: sessionId) {
                    insertWithAutoSpacer(text, client: client, config: config, policy: policy)
                }
                RimeEngine.shared.clearComposition(sessionId: sessionId)
                clearClientMarkedTextIfNeeded(client)
                highlightedGridIndex = nil
                MainActor.assumeIsolated {
                    CandidatePanelController.shared.hide()
                }
            }
        }

        let nextAscii = !currentAscii
        RimeEngine.shared.setOption(sessionId: sessionId, name: "ascii_mode", value: nextAscii)
        asciiModeBeforeCapsLock = nil
        flashStatusHUD(
            badge: nextAscii ? "A" : "中",
            message: nextAscii ? "英文" : "中文",
            client: client,
            enabled: config.statusHudEnabled
        )
        refreshUI(client: client, config: config, policy: policy)
        return false
    }

    // MARK: - CandidatePanelController Pointer Callbacks

    private func handlePanelSelectCandidate(index: Int, expectedEpoch: UInt64) {
        guard ActiveControllerEpoch.shared.isCurrent(expectedEpoch),
              activationEpoch == expectedEpoch,
              sessionId != 0 else {
            return
        }

        _ = RimeEngine.shared.selectCandidate(sessionId: sessionId, index: index)
        if let commitText = RimeEngine.shared.consumeCommit(sessionId: sessionId),
           let client = activeClient() {
            insertWithAutoSpacer(commitText, client: client)
        }

        let remaining = RimeEngine.shared.contextSnapshot(sessionId: sessionId)
        if remaining == nil || remaining?.candidates.isEmpty == true {
            highlightedGridIndex = nil
            MainActor.assumeIsolated {
                CandidatePanelController.shared.setExpandedGrid(false)
            }
        }

        if let client = activeClient() {
            refreshUI(client: client)
        } else {
            MainActor.assumeIsolated {
                CandidatePanelController.shared.hide()
            }
        }
    }

    private func handlePanelHighlightCandidate(index: Int, expectedEpoch: UInt64) {
        guard ActiveControllerEpoch.shared.isCurrent(expectedEpoch),
              activationEpoch == expectedEpoch,
              sessionId != 0 else {
            return
        }
        if RimeEngine.shared.highlightCandidate(sessionId: sessionId, index: index) {
            highlightedGridIndex = index
        }
    }

    private func handlePanelDeleteCandidate(index: Int, expectedEpoch: UInt64) {
        guard ActiveControllerEpoch.shared.isCurrent(expectedEpoch),
              activationEpoch == expectedEpoch,
              sessionId != 0 else {
            return
        }
        if RimeEngine.shared.deleteCandidate(sessionId: sessionId, index: index),
           let client = activeClient() {
            refreshUI(client: client)
        }
    }

    private func handlePanelChangePage(backward: Bool, expectedEpoch: UInt64) {
        guard ActiveControllerEpoch.shared.isCurrent(expectedEpoch),
              activationEpoch == expectedEpoch,
              sessionId != 0 else {
            return
        }
        if RimeEngine.shared.changePage(sessionId: sessionId, backward: backward),
           let client = activeClient() {
            refreshUI(client: client)
        }
    }

    private func handlePanelRequestMoreCandidates(
        fromIndex: Int,
        limit: Int,
        expectedEpoch: UInt64
    ) -> [RimeCandidateItem] {
        guard ActiveControllerEpoch.shared.isCurrent(expectedEpoch),
              activationEpoch == expectedEpoch,
              sessionId != 0 else {
            return []
        }
        return RimeEngine.shared.fetchCandidates(sessionId: sessionId, fromIndex: fromIndex, limit: limit)
    }

    // MARK: - Composition, AutoSpacer & UI Sync

    private func commitCompositionInternal(_ sender: Any!, allowHidePanel: Bool) {
        guard sessionId != 0 else {
            if allowHidePanel {
                MainActor.assumeIsolated {
                    CandidatePanelController.shared.hide()
                }
            }
            return
        }

        _ = RimeEngine.shared.commitComposition(sessionId: sessionId)
        let targetClient = (sender as? IMKTextInput) ?? activeClient()
        if let text = RimeEngine.shared.consumeCommit(sessionId: sessionId), let targetClient {
            insertWithAutoSpacer(text, client: targetClient)
        } else if let targetClient {
            clearClientMarkedTextIfNeeded(targetClient)
        }

        RimeEngine.shared.clearComposition(sessionId: sessionId)
        highlightedGridIndex = nil

        if allowHidePanel {
            MainActor.assumeIsolated {
                CandidatePanelController.shared.hide()
            }
        }
    }

    private func clearActiveComposition(client: IMKTextInput) {
        if sessionId != 0 {
            RimeEngine.shared.clearComposition(sessionId: sessionId)
        }
        clearClientMarkedTextIfNeeded(client)
        highlightedGridIndex = nil
        MainActor.assumeIsolated {
            CandidatePanelController.shared.hide()
        }
    }

    private func insertWithAutoSpacer(
        _ commitText: String,
        client: IMKTextInput,
        config: FrontendConfig? = nil,
        policy: EffectiveAppPolicy? = nil
    ) {
        let isSecure = IsSecureEventInputEnabled()
        let resolvedPolicy: EffectiveAppPolicy
        if let policy {
            resolvedPolicy = policy
        } else {
            let bundleID = currentBundleID
            resolvedPolicy = MainActor.assumeIsolated {
                let cfg = config ?? Self.currentFrontendConfig()
                return AppRuleEngine(rules: cfg.appRules).policy(
                    for: bundleID,
                    globalPreeditMode: cfg.appearance.preeditMode,
                    globalAutoSpace: cfg.autoSpaceEnabled,
                    globalVimEscAutoAscii: cfg.vimEscAutoAscii
                )
            }
        }

        let markedRange = client.markedRange()
        let selectedRange = client.selectedRange()
        let insertionLocation: Int
        if markedRange.location != NSNotFound && markedRange.length > 0 {
            insertionLocation = markedRange.location
        } else {
            insertionLocation = selectedRange.location
        }

        var precedingText: String?
        if insertionLocation != NSNotFound && insertionLocation > 0 {
            let queryLength = min(3, insertionLocation)
            let queryRange = NSRange(location: insertionLocation - queryLength, length: queryLength)
            precedingText = client.attributedSubstring(from: queryRange)?.string
        }

        if precedingText == nil {
            let docLength = client.length()
            let clientReportsRealStart = (insertionLocation == 0 && docLength != NSNotFound && docLength > 0)
            if !clientReportsRealStart {
                precedingText = activeAutoSpacerFallback()
            }
        }

        let result = AutoSpacer().formatCommit(
            precedingText: precedingText,
            commitText: commitText,
            isEnabled: resolvedPolicy.autoSpaceEnabled,
            isSecureField: isSecure
        )
        client.insertText(result.text, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
        hasMarkedText = false

        if !isSecure && resolvedPolicy.autoSpaceEnabled {
            recordAutoSpacerFallback(result.text)
        } else {
            clearAutoSpacerFallback()
        }
    }

    private func refreshUI(
        client: IMKTextInput,
        config: FrontendConfig? = nil,
        policy: EffectiveAppPolicy? = nil
    ) {
        let bundleID = currentBundleID
        let (resolvedConfig, resolvedPolicy): (FrontendConfig, EffectiveAppPolicy)
        if let config, let policy {
            resolvedConfig = config
            resolvedPolicy = policy
        } else {
            (resolvedConfig, resolvedPolicy) = MainActor.assumeIsolated {
                let cfg = config ?? Self.currentFrontendConfig()
                let pol = AppRuleEngine(rules: cfg.appRules).policy(
                    for: bundleID,
                    globalPreeditMode: cfg.appearance.preeditMode,
                    globalAutoSpace: cfg.autoSpaceEnabled,
                    globalVimEscAutoAscii: cfg.vimEscAutoAscii
                )
                return (cfg, pol)
            }
        }

        guard sessionId != 0, let snapshot = RimeEngine.shared.contextSnapshot(sessionId: sessionId) else {
            clearClientMarkedTextIfNeeded(client)
            highlightedGridIndex = nil
            MainActor.assumeIsolated {
                CandidatePanelController.shared.hide()
            }
            return
        }

        if resolvedPolicy.preeditMode == .inline && !snapshot.preedit.isEmpty {
            let caretLocation = utf16Offset(forUTF8ByteOffset: snapshot.caretPosition, in: snapshot.preedit)
            client.setMarkedText(
                snapshot.preedit,
                selectionRange: NSRange(location: caretLocation, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: NSNotFound)
            )
            hasMarkedText = true
        } else {
            clearClientMarkedTextIfNeeded(client)
        }

        let targetRect = resolvedCaretRect(client: client)
        let shouldShowPanel = !snapshot.candidates.isEmpty
            || (resolvedPolicy.preeditMode == .panel && !snapshot.preedit.isEmpty)

        if !shouldShowPanel {
            highlightedGridIndex = nil
        }

        MainActor.assumeIsolated {
            let panel = CandidatePanelController.shared
            if !shouldShowPanel {
                panel.hide()
            } else {
                panel.update(
                    snapshot: snapshot,
                    caretRect: targetRect,
                    appearance: resolvedConfig.appearance,
                    preeditOverride: resolvedPolicy.preeditMode,
                    springMotionEnabled: resolvedConfig.springMotionEnabled
                )
            }
        }
    }

    // MARK: - Helpers

    private func ensureSession() {
        if sessionId == 0 || !RimeEngine.shared.findSession(sessionId) {
            sessionId = RimeEngine.shared.createSession()
        }
    }

    private func activeClient() -> IMKTextInput? {
        self.client() ?? (lastClientRef as? IMKTextInput)
    }

    private func isSnapshotComposing(_ snapshot: RimeContextSnapshot?) -> Bool {
        guard let snapshot else { return false }
        return !snapshot.preedit.isEmpty || !snapshot.candidates.isEmpty
    }

    private func clearClientMarkedTextIfNeeded(_ client: IMKTextInput) {
        guard hasMarkedText else { return }
        client.setMarkedText(
            "",
            selectionRange: NSRange(location: 0, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: NSNotFound)
        )
        hasMarkedText = false
    }

    private func utf16Offset(forUTF8ByteOffset byteOffset: Int, in string: String) -> Int {
        let utf8 = string.utf8
        if byteOffset <= 0 {
            return 0
        }
        if byteOffset >= utf8.count {
            return (string as NSString).length
        }
        let targetIdx = utf8.index(utf8.startIndex, offsetBy: byteOffset)
        guard let scalarIdx = targetIdx.samePosition(in: string.unicodeScalars) else {
            return (string as NSString).length
        }
        return (String(string[..<scalarIdx]) as NSString).length
    }

    private func resolvedCaretRect(client: IMKTextInput?) -> NSRect {
        guard let client else { return cachedCaretRect }
        var lineRect = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &lineRect)
        if isUsableCaretRect(lineRect) {
            cachedCaretRect = lineRect
        }
        return cachedCaretRect
    }

    private func isUsableCaretRect(_ rect: NSRect) -> Bool {
        guard rect != .zero,
              rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.size.width.isFinite, rect.size.height.isFinite,
              rect.size.height > 0 else {
            return false
        }
        return MainActor.assumeIsolated {
            NSScreen.screens.contains { screen in
                screen.frame.insetBy(dx: -80, dy: -80).contains(rect.origin)
            }
        }
    }

    private func flashStatusHUD(badge: String, message: String, client: IMKTextInput?, enabled: Bool) {
        let rect = resolvedCaretRect(client: client)
        let nearRect: NSRect? = (rect == .zero) ? nil : rect
        MainActor.assumeIsolated {
            StatusHUDController.shared.show(badge: badge, message: message, near: nearRect, enabled: enabled)
        }
    }

    private func installConfigObserverIfNeeded() {
        guard configObserverBox == nil else { return }
        let weakRef = WeakControllerRef(self)
        let box = ConfigObserverTokenBox()
        box.token = NotificationCenter.default.addObserver(
            forName: Self.configDidChangeNotification,
            object: nil,
            queue: .main
        ) { _ in
            weakRef.value?.handleConfigDidChange()
        }
        configObserverBox = box
    }

    private func handleConfigDidChange() {
        guard ActiveControllerEpoch.shared.isCurrent(activationEpoch),
              let client = activeClient(),
              sessionId != 0 else {
            return
        }
        let snapshot = RimeEngine.shared.contextSnapshot(sessionId: sessionId)
        if isSnapshotComposing(snapshot) {
            refreshUI(client: client)
        }
    }

    private func activeAutoSpacerFallback() -> String? {
        guard !autoSpacerFallbackBuffer.isEmpty else { return nil }
        let now = ProcessInfo.processInfo.systemUptime
        if now - autoSpacerFallbackTimestamp > Self.autoSpacerFallbackWindow {
            clearAutoSpacerFallback()
            return nil
        }
        return autoSpacerFallbackBuffer
    }

    private func recordAutoSpacerFallback(_ text: String) {
        guard !text.isEmpty else { return }
        autoSpacerFallbackBuffer = String(text.suffix(Self.autoSpacerFallbackMaxLength))
        autoSpacerFallbackTimestamp = ProcessInfo.processInfo.systemUptime
    }

    private func appendAutoSpacerFallback(_ text: String) {
        guard !text.isEmpty else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - autoSpacerFallbackTimestamp > Self.autoSpacerFallbackWindow {
            autoSpacerFallbackBuffer = ""
        }
        autoSpacerFallbackBuffer = String((autoSpacerFallbackBuffer + text).suffix(Self.autoSpacerFallbackMaxLength))
        autoSpacerFallbackTimestamp = now
    }

    private func clearAutoSpacerFallback() {
        autoSpacerFallbackBuffer = ""
        autoSpacerFallbackTimestamp = 0
    }

    @MainActor
    private static func currentFrontendConfig() -> FrontendConfig {
        (AppDelegate.shared ?? (NSApp.delegate as? AppDelegate))?.frontendConfig ?? .default
    }
}

