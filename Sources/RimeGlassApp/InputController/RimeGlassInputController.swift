import Carbon
import Cocoa
import InputMethodKit
import RimeGlassBridge
import RimeGlassCore

final class RimeGlassInputController: IMKInputController {
    private var sessionId: RimeGlassSessionId = 0
    private var activationEpoch: UInt64 = 0
    private var currentBundleID: String?
    private var tapDetector = ModifierTapDetector()
    private var cachedCaretRect: NSRect = .zero

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        activationEpoch &+= 1
        let client = sender as? IMKTextInput
        let bundleID = client?.bundleIdentifier()
        currentBundleID = bundleID

        if sessionId == 0 || !RimeEngine.shared.findSession(sessionId) {
            sessionId = RimeEngine.shared.createSession()
        }

        let policy = MainActor.assumeIsolated {
            let config = (NSApp.delegate as? AppDelegate)?.frontendConfig ?? .default
            return AppRuleEngine(rules: config.appRules).policy(
                for: bundleID,
                globalPreeditMode: config.appearance.preeditMode,
                globalAutoSpace: config.autoSpaceEnabled,
                globalVimEscAutoAscii: config.vimEscAutoAscii
            )
        }

        if sessionId != 0 {
            RimeEngine.shared.setOption(sessionId: sessionId, name: "ascii_mode", value: policy.initialAsciiMode)
        }
    }

    override func deactivateServer(_ sender: Any!) {
        let expectedEpoch = activationEpoch
        commitComposition(sender)
        let shouldHide = (expectedEpoch == activationEpoch)
        MainActor.assumeIsolated {
            if shouldHide {
                CandidatePanelController.shared.hide()
            }
        }
        super.deactivateServer(sender)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, let client = sender as? IMKTextInput else { return false }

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

        if sessionId == 0 || !RimeEngine.shared.findSession(sessionId) {
            sessionId = RimeEngine.shared.createSession()
        }
        guard sessionId != 0 else { return false }

        guard let translated = KeyEventTranslator.translate(event) else {
            return false
        }

        let handled = RimeEngine.shared.processKey(
            sessionId: sessionId,
            keycode: translated.keycode,
            modifiers: translated.modifiers
        )

        if let commitText = RimeEngine.shared.consumeCommit(sessionId: sessionId) {
            insertWithAutoSpacer(commitText, client: client)
        }

        refreshUI(client: client)
        return handled
    }

    override func commitComposition(_ sender: Any!) {
        guard sessionId != 0 else { return }
        _ = RimeEngine.shared.commitComposition(sessionId: sessionId)
        if let text = RimeEngine.shared.consumeCommit(sessionId: sessionId),
           let client = sender as? IMKTextInput ?? self.client() {
            insertWithAutoSpacer(text, client: client)
        }
        RimeEngine.shared.clearComposition(sessionId: sessionId)
        MainActor.assumeIsolated {
            CandidatePanelController.shared.hide()
        }
    }

    override func menu() -> NSMenu! {
        nonisolated(unsafe) let targetSelf = self
        nonisolated(unsafe) var builtMenu: NSMenu!
        MainActor.assumeIsolated {
            let menu = NSMenu(title: "RimeGlass")
            let deployItem = NSMenuItem(title: "重新部署词库", action: #selector(triggerDeploy(_:)), keyEquivalent: "")
            deployItem.target = targetSelf
            menu.addItem(deployItem)

            let settingsItem = NSMenuItem(title: "RimeGlass 偏好设置…", action: #selector(openSettings(_:)), keyEquivalent: "")
            settingsItem.target = targetSelf
            menu.addItem(settingsItem)
            builtMenu = menu
        }
        return builtMenu
    }

    @objc private func triggerDeploy(_ sender: Any?) {
        DispatchQueue.global(qos: .userInitiated).async {
            _ = RimeEngine.shared.deployWorkspace()
        }
    }

    @objc private func openSettings(_ sender: Any?) {
        MainActor.assumeIsolated {
            SettingsWindowController.shared.show()
        }
    }

    private func handleFlagsChanged(_ event: NSEvent, client: IMKTextInput) -> Bool {
        let isShiftDown = event.modifierFlags.contains(.shift)
        // macOS left Shift keyCode = 56, right Shift keyCode = 60
        let side: ShiftSide? = switch event.keyCode {
        case 56: .left
        case 60: .right
        default: nil
        }
        guard let side else { return false }

        if isShiftDown {
            tapDetector.onShiftDown(side: side, at: event.timestamp)
        } else if let tappedSide = tapDetector.onShiftUp(side: side, at: event.timestamp), sessionId != 0 {
            _ = tappedSide
            let currentAscii = RimeEngine.shared.getOption(sessionId: sessionId, name: "ascii_mode")
            if !currentAscii {
                commitComposition(client)
            }
            RimeEngine.shared.setOption(sessionId: sessionId, name: "ascii_mode", value: !currentAscii)
            refreshUI(client: client)
        }
        return false
    }

    private func insertWithAutoSpacer(_ commitText: String, client: IMKTextInput) {
        let isSecure = IsSecureEventInputEnabled()
        let selectedRange = client.selectedRange()
        var precedingText: String?
        if selectedRange.location != NSNotFound && selectedRange.location > 0 {
            let queryRange = NSRange(location: selectedRange.location - 1, length: 1)
            precedingText = client.attributedSubstring(from: queryRange)?.string
        }

        let bundleID = currentBundleID
        let policy = MainActor.assumeIsolated {
            let config = (NSApp.delegate as? AppDelegate)?.frontendConfig ?? .default
            return AppRuleEngine(rules: config.appRules).policy(
                for: bundleID,
                globalPreeditMode: config.appearance.preeditMode,
                globalAutoSpace: config.autoSpaceEnabled,
                globalVimEscAutoAscii: config.vimEscAutoAscii
            )
        }

        let result = AutoSpacer().formatCommit(
            precedingText: precedingText,
            commitText: commitText,
            isEnabled: policy.autoSpaceEnabled,
            isSecureField: isSecure
        )
        client.insertText(result.text, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
    }

    private func refreshUI(client: IMKTextInput) {
        guard sessionId != 0, let snapshot = RimeEngine.shared.contextSnapshot(sessionId: sessionId) else {
            MainActor.assumeIsolated {
                CandidatePanelController.shared.hide()
            }
            return
        }

        if snapshot.preedit.isEmpty {
            client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
        } else {
            let nsPreedit = snapshot.preedit as NSString
            client.setMarkedText(
                snapshot.preedit,
                selectionRange: NSRange(location: nsPreedit.length, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: NSNotFound)
            )
        }

        var lineRect = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &lineRect)
        if lineRect != .zero {
            cachedCaretRect = lineRect
        }
        let targetRect = cachedCaretRect

        MainActor.assumeIsolated {
            if snapshot.candidates.isEmpty {
                CandidatePanelController.shared.hide()
            } else {
                CandidatePanelController.shared.update(snapshot: snapshot, caretRect: targetRect)
            }
        }
    }
}
