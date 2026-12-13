import Cocoa

enum KeyEventTranslator {
    static func translate(_ event: NSEvent) -> (keycode: Int32, modifiers: Int32)? {
        let flags = event.modifierFlags
        if flags.contains(.command) || flags.contains(.control) || flags.contains(.option) {
            // Let standard system/application shortcuts pass through in M0 unless explicitly handled
            if flags.contains(.command) {
                return nil
            }
        }

        var rimeMods: Int32 = 0
        if flags.contains(.shift) { rimeMods |= 0x0001 }
        if flags.contains(.capsLock) { rimeMods |= 0x0002 }
        if flags.contains(.control) { rimeMods |= 0x0004 }
        if flags.contains(.option) { rimeMods |= 0x0008 }

        let keycode: Int32?
        switch event.keyCode {
        case 0x24, 0x4c: keycode = 0xff0d // Return / Enter
        case 0x30: keycode = 0xff09       // Tab
        case 0x33: keycode = 0xff08       // BackSpace
        case 0x35: keycode = 0xff1b       // Escape
        case 0x75: keycode = 0xffff       // Forward Delete
        case 0x7b: keycode = 0xff51       // Left
        case 0x7c: keycode = 0xff53       // Right
        case 0x7d: keycode = 0xff54       // Down
        case 0x7e: keycode = 0xff52       // Up
        case 0x74: keycode = 0xff55       // Page Up
        case 0x79: keycode = 0xff56       // Page Down
        case 0x73: keycode = 0xff50       // Home
        case 0x77: keycode = 0xff57       // End
        case 0x31: keycode = 0x0020       // Space
        default:
            if let chars = event.characters, let scalar = chars.unicodeScalars.first, chars.unicodeScalars.count == 1 {
                let value = scalar.value
                if value >= 0x20 && value <= 0x7e {
                    keycode = Int32(value)
                } else {
                    keycode = nil
                }
            } else {
                keycode = nil
            }
        }

        guard let resolvedKeycode = keycode else { return nil }
        return (resolvedKeycode, rimeMods)
    }
}
