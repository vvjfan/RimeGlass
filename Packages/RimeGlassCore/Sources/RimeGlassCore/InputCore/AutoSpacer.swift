import Foundation

public struct AutoSpacerResult: Sendable, Equatable {
    public let text: String
    public let insertedLeadingSpace: Bool

    public init(text: String, insertedLeadingSpace: Bool) {
        self.text = text
        self.insertedLeadingSpace = insertedLeadingSpace
    }
}

public struct AutoSpacer: Sendable {
    public init() {}

    public func formatCommit(
        precedingText: String?,
        commitText: String,
        isEnabled: Bool,
        isSecureField: Bool
    ) -> AutoSpacerResult {
        guard isEnabled, !isSecureField,
              let precedingText, !precedingText.isEmpty,
              let prevLast = precedingText.last,
              let nextFirst = commitText.first else {
            return AutoSpacerResult(text: commitText, insertedLeadingSpace: false)
        }

        if prevLast.isWhitespace || nextFirst.isWhitespace {
            return AutoSpacerResult(text: commitText, insertedLeadingSpace: false)
        }

        if precedingText.hasSuffix("://") || precedingText.hasSuffix("/") {
            return AutoSpacerResult(text: commitText, insertedLeadingSpace: false)
        }

        let needsSpace = (Self.isCJK(prevLast) && Self.isAsciiAlphanumeric(nextFirst))
            || (Self.isAsciiAlphanumeric(prevLast) && Self.isCJK(nextFirst))

        if needsSpace {
            return AutoSpacerResult(text: " " + commitText, insertedLeadingSpace: true)
        }
        return AutoSpacerResult(text: commitText, insertedLeadingSpace: false)
    }

    public static func isCJK(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else {
            return ch.unicodeScalars.contains(where: isCJKScalar)
        }
        return isCJKScalar(scalar)
    }

    private static func isCJKScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x4E00...0x9FFF,
             0x3400...0x4DBF,
             0x20000...0x2EBEF:
            return true
        default:
            return false
        }
    }

    public static func isAsciiAlphanumeric(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else {
            return false
        }
        switch scalar.value {
        case 0x30...0x39, // 0-9
             0x41...0x5A, // A-Z
             0x61...0x7A: // a-z
            return true
        default:
            return false
        }
    }
}
