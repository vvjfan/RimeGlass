import Cocoa
import RimeGlassCore

struct ResolvedGlassTheme {
    let glassStyle: NSGlassEffectView.Style
    let glassTintColor: NSColor?
    let faithfulBackgroundColor: NSColor?
    let faithfulBorderColor: NSColor?
    let faithfulBorderWidth: CGFloat

    let surfaceBorderColor: NSColor?
    let surfaceBorderWidth: CGFloat
    let usesNativeGlassDepthOverlay: Bool

    let cornerRadius: CGFloat
    let expandedGridCornerRadius: CGFloat
    let selectionCornerRadius: CGFloat

    let selectionFillColor: NSColor
    let selectionBorderColor: NSColor?
    let selectionShadowColor: NSColor?
    let selectionShadowRadius: CGFloat
    let selectionShadowOffset: CGSize
    let selectionUsesSpecularSheen: Bool
    let hoverFillColor: NSColor

    let preeditTextColor: NSColor
    let preeditHighlightedColor: NSColor
    let separatorColor: NSColor

    let candidateTextColor: NSColor
    let highlightedCandidateTextColor: NSColor
    let labelTextColor: NSColor
    let highlightedLabelTextColor: NSColor
    let commentTextColor: NSColor
    let highlightedCommentTextColor: NSColor
    let accessoryTintColor: NSColor

    let candidateFont: NSFont
    let highlightedCandidateFont: NSFont
    let labelFont: NSFont
    let commentFont: NSFont
    let preeditFont: NSFont

    let panelInsets: NSEdgeInsets
    let itemPadding: NSEdgeInsets
    let itemSpacing: CGFloat
    let rowSpacing: CGFloat

    let layoutMode: CandidateLayoutMode
    let preeditMode: PreeditDisplayMode
}

@MainActor
enum GlassThemeRenderer {
    static func resolve(
        appearance: AppearanceConfiguration,
        preeditOverride: PreeditDisplayMode? = nil
    ) -> ResolvedGlassTheme {
        let effectivePreedit = preeditOverride ?? appearance.preeditMode
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast

        let glassStyle: NSGlassEffectView.Style = if reduceTransparency {
            .regular
        } else {
            appearance.glassMaterialStyle == .clear ? .clear : .regular
        }

        let paddingMetrics = metrics(for: appearance.density)

        if appearance.themeSourceMode == .squirrelSkin, let scheme = appearance.activeSquirrelScheme {
            return resolveSquirrelTheme(
                scheme: scheme,
                appearance: appearance,
                effectivePreedit: effectivePreedit,
                glassStyle: glassStyle,
                reduceTransparency: reduceTransparency,
                increaseContrast: increaseContrast,
                metrics: paddingMetrics
            )
        }

        return resolveNativeTheme(
            appearance: appearance,
            effectivePreedit: effectivePreedit,
            glassStyle: glassStyle,
            increaseContrast: increaseContrast,
            metrics: paddingMetrics
        )
    }

    private struct DensityMetrics {
        let panelInsets: NSEdgeInsets
        let itemPadding: NSEdgeInsets
        let itemSpacing: CGFloat
        let rowSpacing: CGFloat
    }

    private static func metrics(for density: DensityPreset) -> DensityMetrics {
        switch density {
        case .compact:
            return DensityMetrics(
                panelInsets: NSEdgeInsets(top: 5, left: 8, bottom: 5, right: 8),
                itemPadding: NSEdgeInsets(top: 3, left: 7, bottom: 3, right: 7),
                itemSpacing: 4,
                rowSpacing: 3
            )
        case .standard:
            return DensityMetrics(
                panelInsets: NSEdgeInsets(top: 7, left: 10, bottom: 7, right: 10),
                itemPadding: NSEdgeInsets(top: 4, left: 9, bottom: 4, right: 9),
                itemSpacing: 6,
                rowSpacing: 4
            )
        case .relaxed:
            return DensityMetrics(
                panelInsets: NSEdgeInsets(top: 9, left: 13, bottom: 9, right: 13),
                itemPadding: NSEdgeInsets(top: 5, left: 11, bottom: 5, right: 11),
                itemSpacing: 8,
                rowSpacing: 6
            )
        }
    }

    private static func adaptiveGlassPerimeterColor(increaseContrast: Bool) -> NSColor {
        NSColor(name: nil) { nsAppearance in
            let isDark = nsAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            if isDark {
                return NSColor.white.withAlphaComponent(increaseContrast ? 0.34 : 0.20)
            } else {
                return NSColor(srgbRed: 0.06, green: 0.09, blue: 0.16, alpha: increaseContrast ? 0.24 : 0.14)
            }
        }
    }

    private static func resolveNativeTheme(
        appearance: AppearanceConfiguration,
        effectivePreedit: PreeditDisplayMode,
        glassStyle: NSGlassEffectView.Style,
        increaseContrast: Bool,
        metrics: DensityMetrics
    ) -> ResolvedGlassTheme {
        let baseSize = CGFloat(min(max(appearance.fontSize, 12), 28))
        let cornerRadius = CGFloat(min(max(appearance.cornerRadius, 8), 28))
        let expandedGridCornerRadius = min(max(cornerRadius, 14), 20)
        let selectionCornerRadius = max(8, min(cornerRadius - 4, 16))

        let glassTintColor: NSColor? = switch appearance.tintPreset {
        case .adaptive:
            nil
        case .accent:
            NSColor.controlAccentColor.withAlphaComponent(0.20)
        case .teal:
            NSColor.systemTeal.withAlphaComponent(0.20)
        case .amber:
            NSColor.systemOrange.withAlphaComponent(0.18)
        }

        let selectionFillColor: NSColor
        let selectionBorderColor: NSColor?
        let selectionShadowColor: NSColor?
        let selectionShadowRadius: CGFloat
        let selectionShadowOffset: CGSize
        let selectionUsesSpecularSheen: Bool
        let highlightedCandidateTextColor: NSColor
        let highlightedLabelTextColor: NSColor
        let highlightedCommentTextColor: NSColor

        switch appearance.selectionPillStyle {
        case .accent:
            selectionFillColor = NSColor.controlAccentColor.withAlphaComponent(increaseContrast ? 0.96 : 0.90)
            selectionBorderColor = NSColor.white.withAlphaComponent(increaseContrast ? 0.40 : 0.28)
            selectionShadowColor = NSColor.controlAccentColor.withAlphaComponent(0.28)
            selectionShadowRadius = 6.0
            selectionShadowOffset = CGSize(width: 0, height: -2.0)
            selectionUsesSpecularSheen = true
            highlightedCandidateTextColor = .white
            highlightedLabelTextColor = NSColor.white.withAlphaComponent(0.90)
            highlightedCommentTextColor = NSColor.white.withAlphaComponent(0.84)
        case .glass:
            let highContrast = increaseContrast
            selectionFillColor = NSColor(name: nil) { nsAppearance in
                let isDark = nsAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                if isDark {
                    return NSColor.white.withAlphaComponent(highContrast ? 0.28 : 0.20)
                } else {
                    return NSColor.white.withAlphaComponent(highContrast ? 0.92 : 0.82)
                }
            }
            selectionBorderColor = NSColor(name: nil) { nsAppearance in
                let isDark = nsAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                if isDark {
                    return NSColor.white.withAlphaComponent(highContrast ? 0.42 : 0.30)
                } else {
                    return NSColor.white.withAlphaComponent(0.95)
                }
            }
            selectionShadowColor = NSColor(name: nil) { nsAppearance in
                let isDark = nsAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return NSColor.black.withAlphaComponent(isDark ? 0.34 : 0.13)
            }
            selectionShadowRadius = 5.0
            selectionShadowOffset = CGSize(width: 0, height: -1.5)
            selectionUsesSpecularSheen = true
            highlightedCandidateTextColor = .labelColor
            highlightedLabelTextColor = .controlAccentColor
            highlightedCommentTextColor = .secondaryLabelColor
        }

        return ResolvedGlassTheme(
            glassStyle: glassStyle,
            glassTintColor: glassTintColor,
            faithfulBackgroundColor: nil,
            faithfulBorderColor: nil,
            faithfulBorderWidth: 0,
            surfaceBorderColor: adaptiveGlassPerimeterColor(increaseContrast: increaseContrast),
            surfaceBorderWidth: 1.0,
            usesNativeGlassDepthOverlay: true,
            cornerRadius: cornerRadius,
            expandedGridCornerRadius: expandedGridCornerRadius,
            selectionCornerRadius: selectionCornerRadius,
            selectionFillColor: selectionFillColor,
            selectionBorderColor: selectionBorderColor,
            selectionShadowColor: selectionShadowColor,
            selectionShadowRadius: selectionShadowRadius,
            selectionShadowOffset: selectionShadowOffset,
            selectionUsesSpecularSheen: selectionUsesSpecularSheen,
            hoverFillColor: NSColor.labelColor.withAlphaComponent(increaseContrast ? 0.10 : 0.06),
            preeditTextColor: .labelColor,
            preeditHighlightedColor: .controlAccentColor,
            separatorColor: .separatorColor,
            candidateTextColor: .labelColor,
            highlightedCandidateTextColor: highlightedCandidateTextColor,
            labelTextColor: .secondaryLabelColor,
            highlightedLabelTextColor: highlightedLabelTextColor,
            commentTextColor: NSColor.secondaryLabelColor.withAlphaComponent(0.82),
            highlightedCommentTextColor: highlightedCommentTextColor,
            accessoryTintColor: .secondaryLabelColor,
            candidateFont: .systemFont(ofSize: baseSize, weight: .regular),
            highlightedCandidateFont: .systemFont(ofSize: baseSize, weight: .semibold),
            labelFont: .monospacedDigitSystemFont(ofSize: max(10, round(baseSize * 0.75)), weight: .medium),
            commentFont: .systemFont(ofSize: max(10, round(baseSize * 0.75)), weight: .regular),
            preeditFont: .systemFont(ofSize: max(11, round(baseSize * 0.875)), weight: .regular),
            panelInsets: metrics.panelInsets,
            itemPadding: metrics.itemPadding,
            itemSpacing: metrics.itemSpacing,
            rowSpacing: metrics.rowSpacing,
            layoutMode: appearance.layoutMode,
            preeditMode: effectivePreedit
        )
    }

    private static func resolveSquirrelTheme(
        scheme: SquirrelColorScheme,
        appearance: AppearanceConfiguration,
        effectivePreedit: PreeditDisplayMode,
        glassStyle: NSGlassEffectView.Style,
        reduceTransparency: Bool,
        increaseContrast: Bool,
        metrics: DensityMetrics
    ) -> ResolvedGlassTheme {
        let baseSize = CGFloat(min(max(scheme.fontPoint ?? appearance.fontSize, 12), 28))
        let cornerRadius = CGFloat(min(max(scheme.cornerRadius ?? appearance.cornerRadius, 4), 28))
        let expandedGridCornerRadius = min(max(cornerRadius, 14), 20)
        let selectionCornerRadius = CGFloat(
            min(max(scheme.hilitedCornerRadius ?? Double(max(8, cornerRadius - 4)), 4), 24)
        )

        let colorSpace = scheme.colorSpace
        let rawBackColor = scheme.backColor.map { nsColor(from: $0, space: colorSpace) }
        let rawBorderColor = scheme.borderColor.map { nsColor(from: $0, space: colorSpace) }

        let glassTintColor: NSColor?
        let faithfulBackgroundColor: NSColor?
        let faithfulBorderColor: NSColor?
        let faithfulBorderWidth: CGFloat
        let surfaceBorderColor: NSColor?
        let surfaceBorderWidth: CGFloat
        let usesNativeGlassDepthOverlay: Bool

        switch appearance.squirrelBlendMode {
        case .glassTint:
            if let backRGBA = scheme.backColor {
                let clampedAlpha = min(max(backRGBA.a, 0.15), 0.45)
                glassTintColor = nsColor(
                    from: RGBAColor(r: backRGBA.r, g: backRGBA.g, b: backRGBA.b, a: clampedAlpha),
                    space: colorSpace
                )
            } else {
                glassTintColor = nil
            }
            faithfulBackgroundColor = nil
            faithfulBorderColor = nil
            faithfulBorderWidth = 0
            surfaceBorderColor = adaptiveGlassPerimeterColor(increaseContrast: increaseContrast)
            surfaceBorderWidth = 1.0
            usesNativeGlassDepthOverlay = true
        case .faithful:
            glassTintColor = nil
            if let backRGBA = scheme.backColor {
                let alpha = reduceTransparency ? 1.0 : backRGBA.a
                faithfulBackgroundColor = nsColor(
                    from: RGBAColor(r: backRGBA.r, g: backRGBA.g, b: backRGBA.b, a: alpha),
                    space: colorSpace
                )
            } else {
                faithfulBackgroundColor = NSColor.windowBackgroundColor
            }
            faithfulBorderColor = rawBorderColor ?? adaptiveGlassPerimeterColor(increaseContrast: increaseContrast)
            faithfulBorderWidth = 1.0
            surfaceBorderColor = faithfulBorderColor
            surfaceBorderWidth = faithfulBorderWidth
            usesNativeGlassDepthOverlay = false
        }

        let faithfulFallbackTextColor: NSColor = {
            if appearance.squirrelBlendMode == .faithful, let back = scheme.backColor, back.a > 0.45 {
                let luminance = 0.2126 * back.r + 0.7152 * back.g + 0.0722 * back.b
                return luminance < 0.45 ? NSColor(white: 0.96, alpha: 1.0) : NSColor(white: 0.10, alpha: 1.0)
            }
            return .labelColor
        }()

        let candidateColor = scheme.candidateTextColor.map { nsColor(from: $0, space: colorSpace) }
            ?? scheme.textColor.map { nsColor(from: $0, space: colorSpace) }
            ?? faithfulFallbackTextColor

        let selectionFill = scheme.hilitedCandidateBackColor.map { nsColor(from: $0, space: colorSpace) }
            ?? NSColor.controlAccentColor.withAlphaComponent(0.88)

        let highlightedCandidateColor = scheme.hilitedCandidateTextColor.map { nsColor(from: $0, space: colorSpace) }
            ?? scheme.hilitedTextColor.map { nsColor(from: $0, space: colorSpace) }
            ?? (scheme.hilitedCandidateBackColor != nil ? contrastingForeground(for: scheme.hilitedCandidateBackColor!) : .white)

        let labelColor = scheme.labelColor.map { nsColor(from: $0, space: colorSpace) }
            ?? candidateColor.withAlphaComponent(0.68)

        let highlightedLabelColor = scheme.hilitedCandidateLabelColor.map { nsColor(from: $0, space: colorSpace) }
            ?? highlightedCandidateColor.withAlphaComponent(0.88)

        let commentColor = scheme.commentTextColor.map { nsColor(from: $0, space: colorSpace) }
            ?? candidateColor.withAlphaComponent(0.60)

        let highlightedCommentColor = scheme.hilitedCommentTextColor.map { nsColor(from: $0, space: colorSpace) }
            ?? highlightedCandidateColor.withAlphaComponent(0.82)

        let preeditColor = scheme.textColor.map { nsColor(from: $0, space: colorSpace) } ?? candidateColor
        let preeditHighlightColor = scheme.hilitedTextColor.map { nsColor(from: $0, space: colorSpace) } ?? highlightedCandidateColor

        let candidateFont = resolveFont(faceList: scheme.fontFace, size: baseSize, isHighlighted: false)
        let highlightedFont = resolveFont(faceList: scheme.fontFace, size: baseSize, isHighlighted: true)

        _ = rawBackColor

        let selectionShadow = scheme.hilitedCandidateBackColor != nil
            ? NSColor.black.withAlphaComponent(0.18)
            : NSColor.controlAccentColor.withAlphaComponent(0.26)

        return ResolvedGlassTheme(
            glassStyle: glassStyle,
            glassTintColor: glassTintColor,
            faithfulBackgroundColor: faithfulBackgroundColor,
            faithfulBorderColor: faithfulBorderColor,
            faithfulBorderWidth: faithfulBorderWidth,
            surfaceBorderColor: surfaceBorderColor,
            surfaceBorderWidth: surfaceBorderWidth,
            usesNativeGlassDepthOverlay: usesNativeGlassDepthOverlay,
            cornerRadius: cornerRadius,
            expandedGridCornerRadius: expandedGridCornerRadius,
            selectionCornerRadius: selectionCornerRadius,
            selectionFillColor: selectionFill,
            selectionBorderColor: increaseContrast ? highlightedCandidateColor.withAlphaComponent(0.28) : nil,
            selectionShadowColor: selectionShadow,
            selectionShadowRadius: 4.0,
            selectionShadowOffset: CGSize(width: 0, height: -1.5),
            selectionUsesSpecularSheen: appearance.squirrelBlendMode == .glassTint,
            hoverFillColor: candidateColor.withAlphaComponent(increaseContrast ? 0.14 : 0.08),
            preeditTextColor: preeditColor,
            preeditHighlightedColor: preeditHighlightColor,
            separatorColor: candidateColor.withAlphaComponent(0.18),
            candidateTextColor: candidateColor,
            highlightedCandidateTextColor: highlightedCandidateColor,
            labelTextColor: labelColor,
            highlightedLabelTextColor: highlightedLabelColor,
            commentTextColor: commentColor,
            highlightedCommentTextColor: highlightedCommentColor,
            accessoryTintColor: labelColor,
            candidateFont: candidateFont,
            highlightedCandidateFont: highlightedFont,
            labelFont: .monospacedDigitSystemFont(ofSize: max(10, round(baseSize * 0.75)), weight: .medium),
            commentFont: .systemFont(ofSize: max(10, round(baseSize * 0.75)), weight: .regular),
            preeditFont: .systemFont(ofSize: max(11, round(baseSize * 0.875)), weight: .regular),
            panelInsets: metrics.panelInsets,
            itemPadding: metrics.itemPadding,
            itemSpacing: metrics.itemSpacing,
            rowSpacing: metrics.rowSpacing,
            layoutMode: appearance.layoutMode,
            preeditMode: effectivePreedit
        )
    }

    private static func nsColor(from rgba: RGBAColor, space: SquirrelColorSpace) -> NSColor {
        switch space {
        case .srgb:
            return NSColor(srgbRed: rgba.r, green: rgba.g, blue: rgba.b, alpha: rgba.a)
        case .displayP3:
            return NSColor(displayP3Red: rgba.r, green: rgba.g, blue: rgba.b, alpha: rgba.a)
        }
    }

    private static func contrastingForeground(for background: RGBAColor) -> NSColor {
        let luminance = 0.2126 * background.r + 0.7152 * background.g + 0.0722 * background.b
        return luminance < 0.52 ? .white : NSColor(white: 0.10, alpha: 1.0)
    }

    private static func resolveFont(faceList: String?, size: CGFloat, isHighlighted: Bool) -> NSFont {
        if let faceList {
            for rawPart in faceList.split(separator: ",") {
                let faceName = rawPart.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
                if !faceName.isEmpty, let font = NSFont(name: faceName, size: size) {
                    if isHighlighted {
                        return NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
                    }
                    return font
                }
            }
        }
        return .systemFont(ofSize: size, weight: isHighlighted ? .semibold : .regular)
    }
}
