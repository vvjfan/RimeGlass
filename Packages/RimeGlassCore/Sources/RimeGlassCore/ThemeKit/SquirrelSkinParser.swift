import Foundation

public enum SquirrelColorFormat: String, Codable, Sendable, Equatable {
    case abgr
    case argb
    case rgba
}

public enum SquirrelColorSpace: String, Codable, Sendable, Equatable {
    case srgb
    case displayP3 = "display_p3"
}

public struct RGBAColor: Codable, Sendable, Equatable {
    public let r: Double
    public let g: Double
    public let b: Double
    public let a: Double

    public init(r: Double, g: Double, b: Double, a: Double) {
        self.r = min(max(r, 0.0), 1.0)
        self.g = min(max(g, 0.0), 1.0)
        self.b = min(max(b, 0.0), 1.0)
        self.a = min(max(a, 0.0), 1.0)
    }
}

public enum SquirrelColorDecoder {
    public static func decode(_ raw: String, format: SquirrelColorFormat = .abgr) -> RGBAColor? {
        var hex = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if hex.lowercased().hasPrefix("0x") {
            hex = String(hex.dropFirst(2))
        } else if hex.hasPrefix("#") {
            hex = String(hex.dropFirst(1))
        }

        guard hex.count == 6 || hex.count == 8 else { return nil }
        if hex.count == 6 {
            hex = format == .rgba ? (hex + "FF") : ("FF" + hex)
        }

        guard let value = UInt32(hex, radix: 16) else { return nil }

        let rByte: UInt32
        let gByte: UInt32
        let bByte: UInt32
        let aByte: UInt32

        switch format {
        case .argb:
            aByte = (value >> 24) & 0xFF
            rByte = (value >> 16) & 0xFF
            gByte = (value >> 8) & 0xFF
            bByte = value & 0xFF
        case .rgba:
            rByte = (value >> 24) & 0xFF
            gByte = (value >> 16) & 0xFF
            bByte = (value >> 8) & 0xFF
            aByte = value & 0xFF
        case .abgr:
            aByte = (value >> 24) & 0xFF
            bByte = (value >> 16) & 0xFF
            gByte = (value >> 8) & 0xFF
            rByte = value & 0xFF
        }

        return RGBAColor(
            r: Double(rByte) / 255.0,
            g: Double(gByte) / 255.0,
            b: Double(bByte) / 255.0,
            a: Double(aByte) / 255.0
        )
    }
}

public struct SquirrelColorScheme: Codable, Sendable, Equatable {
    public var identifier: String
    public var name: String
    public var author: String?
    public var colorFormat: SquirrelColorFormat
    public var colorSpace: SquirrelColorSpace

    public var backColor: RGBAColor?
    public var borderColor: RGBAColor?
    public var textColor: RGBAColor?
    public var hilitedTextColor: RGBAColor?
    public var candidateTextColor: RGBAColor?
    public var hilitedCandidateBackColor: RGBAColor?
    public var hilitedCandidateTextColor: RGBAColor?
    public var labelColor: RGBAColor?
    public var hilitedCandidateLabelColor: RGBAColor?
    public var commentTextColor: RGBAColor?
    public var hilitedCommentTextColor: RGBAColor?

    public var cornerRadius: Double?
    public var hilitedCornerRadius: Double?
    public var fontFace: String?
    public var fontPoint: Double?
    public var inlinePreedit: Bool?
    public var candidateListLayout: String?

    public init(
        identifier: String = "custom",
        name: String = "Custom",
        author: String? = nil,
        colorFormat: SquirrelColorFormat = .abgr,
        colorSpace: SquirrelColorSpace = .srgb,
        backColor: RGBAColor? = nil,
        borderColor: RGBAColor? = nil,
        textColor: RGBAColor? = nil,
        hilitedTextColor: RGBAColor? = nil,
        candidateTextColor: RGBAColor? = nil,
        hilitedCandidateBackColor: RGBAColor? = nil,
        hilitedCandidateTextColor: RGBAColor? = nil,
        labelColor: RGBAColor? = nil,
        hilitedCandidateLabelColor: RGBAColor? = nil,
        commentTextColor: RGBAColor? = nil,
        hilitedCommentTextColor: RGBAColor? = nil,
        cornerRadius: Double? = nil,
        hilitedCornerRadius: Double? = nil,
        fontFace: String? = nil,
        fontPoint: Double? = nil,
        inlinePreedit: Bool? = nil,
        candidateListLayout: String? = nil
    ) {
        self.identifier = identifier
        self.name = name
        self.author = author
        self.colorFormat = colorFormat
        self.colorSpace = colorSpace
        self.backColor = backColor
        self.borderColor = borderColor
        self.textColor = textColor
        self.hilitedTextColor = hilitedTextColor
        self.candidateTextColor = candidateTextColor
        self.hilitedCandidateBackColor = hilitedCandidateBackColor
        self.hilitedCandidateTextColor = hilitedCandidateTextColor
        self.labelColor = labelColor
        self.hilitedCandidateLabelColor = hilitedCandidateLabelColor
        self.commentTextColor = commentTextColor
        self.hilitedCommentTextColor = hilitedCommentTextColor
        self.cornerRadius = cornerRadius
        self.hilitedCornerRadius = hilitedCornerRadius
        self.fontFace = fontFace
        self.fontPoint = fontPoint
        self.inlinePreedit = inlinePreedit
        self.candidateListLayout = candidateListLayout
    }
}

public enum SquirrelSkinParser {
    public static func parse(yaml: String, identifier fallbackIdentifier: String = "custom") -> SquirrelColorScheme {
        var kv: [String: String] = [:]
        var detectedIdentifier = fallbackIdentifier

        for rawLine in yaml.components(separatedBy: .newlines) {
            let line = stripInlineComment(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            // Capture top-level scheme header such as `nord:`
            if !rawLine.hasPrefix(" ") && !rawLine.hasPrefix("\t") && trimmed.hasSuffix(":") {
                let header = String(trimmed.dropLast()).trimmingCharacters(in: .whitespaces)
                if header != "preset_color_schemes" && header != "style" && !header.isEmpty {
                    detectedIdentifier = unquote(header)
                }
                continue
            }

            guard let colonIndex = trimmed.firstIndex(of: ":") else { continue }
            let key = unquote(String(trimmed[..<colonIndex]).trimmingCharacters(in: .whitespaces))
            let rawValue = String(trimmed[trimmed.index(after: colonIndex)...]).trimmingCharacters(in: .whitespaces)
            guard !rawValue.isEmpty else { continue }
            kv[key] = unquote(rawValue)
        }

        let format = kv["color_format"]
            .flatMap { SquirrelColorFormat(rawValue: $0.lowercased()) } ?? .abgr
        let space = kv["color_space"]
            .flatMap { SquirrelColorSpace(rawValue: $0.lowercased()) } ?? .srgb

        func decodeColor(_ key: String) -> RGBAColor? {
            guard let raw = kv[key] else { return nil }
            return SquirrelColorDecoder.decode(raw, format: format)
        }

        let hilitedLabel = decodeColor("hilited_candidate_label_color") ?? decodeColor("hilited_label_color")

        return SquirrelColorScheme(
            identifier: detectedIdentifier,
            name: kv["name"] ?? detectedIdentifier,
            author: kv["author"],
            colorFormat: format,
            colorSpace: space,
            backColor: decodeColor("back_color"),
            borderColor: decodeColor("border_color"),
            textColor: decodeColor("text_color"),
            hilitedTextColor: decodeColor("hilited_text_color"),
            candidateTextColor: decodeColor("candidate_text_color"),
            hilitedCandidateBackColor: decodeColor("hilited_candidate_back_color"),
            hilitedCandidateTextColor: decodeColor("hilited_candidate_text_color"),
            labelColor: decodeColor("label_color"),
            hilitedCandidateLabelColor: hilitedLabel,
            commentTextColor: decodeColor("comment_text_color"),
            hilitedCommentTextColor: decodeColor("hilited_comment_text_color"),
            cornerRadius: kv["corner_radius"].flatMap(Double.init),
            hilitedCornerRadius: kv["hilited_corner_radius"].flatMap(Double.init),
            fontFace: kv["font_face"],
            fontPoint: kv["font_point"].flatMap(Double.init),
            inlinePreedit: kv["inline_preedit"].flatMap(parseBool),
            candidateListLayout: kv["candidate_list_layout"]
        )
    }

    private static func stripInlineComment(_ line: String) -> String {
        var inSingle = false
        var inDouble = false
        var prevChar: Character?
        var result = ""
        for ch in line {
            if ch == "'" && !inDouble {
                inSingle.toggle()
            } else if ch == "\"" && !inSingle {
                inDouble.toggle()
            } else if ch == "#" && !inSingle && !inDouble {
                // Keep `#RRGGBB` hex values attached to `:` or whitespace? In Squirrel comments start with `#` preceded by whitespace or start of line.
                if prevChar == nil || prevChar == " " || prevChar == "\t" {
                    break
                }
            }
            result.append(ch)
            prevChar = ch
        }
        return result
    }

    private static func unquote(_ s: String) -> String {
        if s.count >= 2 && ((s.hasPrefix("\"") && s.hasSuffix("\"")) || (s.hasPrefix("'") && s.hasSuffix("'"))) {
            return String(s.dropFirst().dropLast())
        }
        return s
    }

    private static func parseBool(_ s: String) -> Bool? {
        switch s.lowercased() {
        case "true", "yes", "1": return true
        case "false", "no", "0": return false
        default: return nil
        }
    }
}
