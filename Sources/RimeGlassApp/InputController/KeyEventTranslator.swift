import Carbon
import Cocoa

enum KeyEventTranslator {
    enum Action: Equatable, Sendable {
        case key(keycode: Int32, modifiers: Int32)
        case clearComposition
    }

    static func action(for event: NSEvent) -> Action? {
        let flags = event.modifierFlags

        if flags.contains(.command) {
            if Int(event.keyCode) == kVK_Delete,
               !flags.contains(.control),
               !flags.contains(.option),
               !flags.contains(.shift) {
                return .clearComposition
            }
            return nil
        }

        var rimeMods: Int32 = 0
        if flags.contains(.shift) { rimeMods |= 0x0001 }
        if flags.contains(.capsLock) { rimeMods |= 0x0002 }
        if flags.contains(.control) { rimeMods |= 0x0004 }
        if flags.contains(.option) { rimeMods |= 0x0008 }

        let keycode: Int32?
        switch Int(event.keyCode) {
        case kVK_Return, kVK_ANSI_KeypadEnter:
            keycode = 0xff0d // Return / Enter
        case kVK_Tab:
            keycode = 0xff09 // Tab
        case kVK_Delete:
            keycode = 0xff08 // BackSpace
        case kVK_Escape:
            keycode = 0xff1b // Escape
        case kVK_ForwardDelete:
            keycode = 0xffff // Forward Delete
        case kVK_LeftArrow:
            keycode = 0xff51 // Left
        case kVK_RightArrow:
            keycode = 0xff53 // Right
        case kVK_DownArrow:
            keycode = 0xff54 // Down
        case kVK_UpArrow:
            keycode = 0xff52 // Up
        case kVK_PageUp:
            keycode = 0xff55 // Page Up
        case kVK_PageDown:
            keycode = 0xff56 // Page Down
        case kVK_Home:
            keycode = 0xff50 // Home
        case kVK_End:
            keycode = 0xff57 // End
        case kVK_Space:
            keycode = 0x0020 // Space
        case kVK_F4:
            keycode = 0xffc1 // F4 (Rime Switcher)
        case kVK_ANSI_Grave where flags.contains(.control):
            keycode = flags.contains(.shift) ? 0x007e : 0x0060 // Ctrl+` (Rime Switcher)
        default:
            let chars = flags.contains(.control)
                ? (event.charactersIgnoringModifiers ?? event.characters)
                : event.characters
            if let chars,
               let scalar = chars.unicodeScalars.first,
               chars.unicodeScalars.count == 1 {
                let value = scalar.value
                if value >= 0x20 && value <= 0x7e {
                    keycode = Int32(value)
                } else if value == 0xF707 {
                    keycode = 0xffc1 // NSF4FunctionKey fallback
                } else {
                    keycode = nil
                }
            } else {
                keycode = nil
            }
        }

        guard let resolvedKeycode = keycode else { return nil }
        return .key(keycode: resolvedKeycode, modifiers: rimeMods)
    }

    static func translate(_ event: NSEvent) -> (keycode: Int32, modifiers: Int32)? {
        guard case .key(let keycode, let modifiers) = action(for: event) else {
            return nil
        }
        return (keycode, modifiers)
    }

    static func invalidatesAutoSpacerBuffer(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags
        if flags.contains(.command) || flags.contains(.control) {
            return true
        }
        switch Int(event.keyCode) {
        case kVK_LeftArrow, kVK_RightArrow, kVK_DownArrow, kVK_UpArrow,
             kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown,
             kVK_Return, kVK_ANSI_KeypadEnter, kVK_Tab,
             kVK_Delete, kVK_ForwardDelete, kVK_Escape:
            return true
        default:
            return false
        }
    }
}

