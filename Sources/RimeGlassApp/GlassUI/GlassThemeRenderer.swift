import Cocoa
import RimeGlassCore

struct ResolvedGlassTheme {
    let glassStyle: NSGlassEffectView.Style
    let glassTintColor: NSColor?
    let separatedTintOverlayColor: NSColor?
    let solidFallbackBackgroundColor: NSColor?
    let faithfulBackgroundColor: NSColor?
    let faithfulBorderColor: NSColor?
    let faithfulBorderWidth: CGFloat

    let reduceTransparency: Bool
    let increaseContrast: Bool
    let isClearGlass: Bool
    let usesNativeGlassDepthOverlay: Bool
    let usesGlassTextShadow: Bool
    let highlightedUsesGlassTextShadow: Bool

    let cornerRadius: CGFloat
    let expandedGridCornerRadius: CGFloat
    let selectionCornerRadius: CGFloat

    let selectionFillColor: NSColor
    let selectionBorderColor: NSColor?
    let selectionBorderWidth: CGFloat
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
            reduceTransparency: reduceTransparency,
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
                panelInsets: NSEdgeInsets(top: 4, left: 8, bottom: 4, right: 8),
                itemPadding: NSEdgeInsets(top: 3, left: 7, bottom: 3, right: 7),
                itemSpacing: LiquidGlassTokens.Space.s1,
                rowSpacing: LiquidGlassTokens.Space.s1
            )
        case .standard:
            return DensityMetrics(
                panelInsets: NSEdgeInsets(top: 6, left: 10, bottom: 6, right: 10),
                itemPadding: NSEdgeInsets(top: 4, left: 9, bottom: 4, right: 9),
                itemSpacing: 6,
                rowSpacing: LiquidGlassTokens.Space.s1
            )
        case .relaxed:
            return DensityMetrics(
                panelInsets: NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12),
                itemPadding: NSEdgeInsets(top: 5, left: 11, bottom: 5, right: 11),
                itemSpacing: LiquidGlassTokens.Space.s2,
                rowSpacing: 6
            )
        }
    }

    private static func adaptiveSolidFallbackColor() -> NSColor {
        NSColor(name: nil) { nsAppearance in
            let isDark = nsAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor(srgbRed: 0.08, green: 0.09, blue: 0.11, alpha: 0.98)
                : NSColor(srgbRed: 0.96, green: 0.97, blue: 0.98, alpha: 0.98)
        }
    }

    private static func adaptiveHairlineSeparator(increaseContrast: Bool) -> NSColor {
        NSColor(name: nil) { nsAppearance in
            let isDark = nsAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            if isDark {
                return NSColor.white.withAlphaComponent(increaseContrast ? 0.28 : 0.10)
            } else {
                return NSColor(srgbRed: 0.06, green: 0.09, blue: 0.16, alpha: increaseContrast ? 0.24 : 0.10)
            }
        }
    }

    private static func resolveNativeTheme(
        appearance: AppearanceConfiguration,
        effectivePreedit: PreeditDisplayMode,
        glassStyle: NSGlassEffectView.Style,
        reduceTransparency: Bool,
        increaseContrast: Bool,
        metrics: DensityMetrics
    ) -> ResolvedGlassTheme {
        let baseSize = CGFloat(min(max(appearance.fontSize, 12), 28))
        let cornerRadius = CGFloat(min(max(appearance.cornerRadius, 8), 28))
        let expandedGridCornerRadius = min(max(cornerRadius, LiquidGlassTokens.Radius.lg), LiquidGlassTokens.Radius.xl2)
        let concentricInset = min(metrics.panelInsets.top, metrics.panelInsets.left)
        let selectionCornerRadius = max(6, min(cornerRadius - concentricInset, LiquidGlassTokens.Radius.xl))

        let isClear = !reduceTransparency && (glassStyle == .clear)
        let glassTintColor: NSColor?
        if reduceTransparency {
            glassTintColor = nil
        } else {
            glassTintColor = switch appearance.tintPreset {
            case .adaptive:
                nil
            case .accent:
                LiquidGlassTokens.NSAccent.blue.withAlphaComponent(0.22)
            case .teal:
                LiquidGlassTokens.NSAccent.cyan.withAlphaComponent(0.20)
            case .amber:
                LiquidGlassTokens.NSAccent.amber.withAlphaComponent(0.20)
            }
        }

        let selectionFillColor: NSColor
        let selectionBorderColor: NSColor?
        let selectionBorderWidth: CGFloat
        let selectionShadowColor: NSColor?
        let selectionShadowRadius: CGFloat
        let selectionShadowOffset: CGSize
        let selectionUsesSpecularSheen: Bool
        let highlightedCandidateTextColor: NSColor
        let highlightedLabelTextColor: NSColor
        let highlightedCommentTextColor: NSColor

        switch appearance.selectionPillStyle {
        case .accent:
            selectionFillColor = NSColor.controlAccentColor.withAlphaComponent(increaseContrast ? 0.96 : 0.92)
            selectionBorderColor = NSColor.white.withAlphaComponent(increaseContrast ? 0.36 : 0.24)
            selectionBorderWidth = increaseContrast ? 0.75 : 0.5
            selectionShadowColor = NSColor.controlAccentColor.withAlphaComponent(0.28)
            selectionShadowRadius = 6.0
            selectionShadowOffset = CGSize(width: 0, height: -2.0)
            selectionUsesSpecularSheen = !reduceTransparency
            highlightedCandidateTextColor = NSColor(white: 0.98, alpha: 1.0)
            highlightedLabelTextColor = NSColor.white.withAlphaComponent(0.90)
            highlightedCommentTextColor = NSColor.white.withAlphaComponent(0.84)
        case .glass:
            let highContrast = increaseContrast
            let opaqueFallback = reduceTransparency
            selectionFillColor = NSColor(name: nil) { nsAppearance in
                let isDark = nsAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                if isDark {
                    if opaqueFallback {
                        return NSColor.white.withAlphaComponent(highContrast ? 0.24 : 0.16)
                    }
                    return NSColor.white.withAlphaComponent(highContrast ? 0.28 : 0.18)
                } else {
                    if opaqueFallback {
                        return NSColor.white
                    }
                    return NSColor.white.withAlphaComponent(highContrast ? 0.94 : 0.84)
                }
            }
            selectionBorderColor = NSColor(name: nil) { nsAppearance in
                let isDark = nsAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                if isDark {
                    return NSColor.white.withAlphaComponent(highContrast ? 0.36 : 0.22)
                } else {
                    return highContrast
                        ? NSColor(srgbRed: 0.06, green: 0.09, blue: 0.16, alpha: 0.22)
                        : NSColor.white.withAlphaComponent(0.95)
                }
            }
            selectionBorderWidth = highContrast ? 0.75 : 0.5
            selectionShadowColor = NSColor(name: nil) { nsAppearance in
                let isDark = nsAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return NSColor.black.withAlphaComponent(isDark ? 0.32 : 0.12)
            }
            selectionShadowRadius = 5.0
            selectionShadowOffset = CGSize(width: 0, height: -1.5)
            selectionUsesSpecularSheen = !reduceTransparency
            highlightedCandidateTextColor = .labelColor
            highlightedLabelTextColor = .controlAccentColor
            highlightedCommentTextColor = .secondaryLabelColor
        }

        let usesGlassTextShadow = !reduceTransparency
        let highlightedUsesGlassTextShadow = usesGlassTextShadow && (appearance.selectionPillStyle == .glass)

        return ResolvedGlassTheme(
            glassStyle: glassStyle,
            glassTintColor: glassTintColor,
            separatedTintOverlayColor: nil,
            solidFallbackBackgroundColor: reduceTransparency ? adaptiveSolidFallbackColor() : nil,
            faithfulBackgroundColor: nil,
            faithfulBorderColor: nil,
            faithfulBorderWidth: 0,
            reduceTransparency: reduceTransparency,
            increaseContrast: increaseContrast,
            isClearGlass: isClear,
            usesNativeGlassDepthOverlay: !reduceTransparency,
            usesGlassTextShadow: usesGlassTextShadow,
            highlightedUsesGlassTextShadow: highlightedUsesGlassTextShadow,
            cornerRadius: cornerRadius,
            expandedGridCornerRadius: expandedGridCornerRadius,
            selectionCornerRadius: selectionCornerRadius,
            selectionFillColor: selectionFillColor,
            selectionBorderColor: selectionBorderColor,
            selectionBorderWidth: selectionBorderWidth,
            selectionShadowColor: selectionShadowColor,
            selectionShadowRadius: selectionShadowRadius,
            selectionShadowOffset: selectionShadowOffset,
            selectionUsesSpecularSheen: selectionUsesSpecularSheen,
            hoverFillColor: NSColor.labelColor.withAlphaComponent(increaseContrast ? 0.10 : 0.06),
            preeditTextColor: .labelColor,
            preeditHighlightedColor: .controlAccentColor,
            separatorColor: adaptiveHairlineSeparator(increaseContrast: increaseContrast),
            candidateTextColor: .labelColor,
            highlightedCandidateTextColor: highlightedCandidateTextColor,
            labelTextColor: .secondaryLabelColor,
            highlightedLabelTextColor: highlightedLabelTextColor,
            commentTextColor: NSColor.secondaryLabelColor.withAlphaComponent(0.84),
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
        let cornerRadius = CGFloat(min(max(scheme.cornerRadius ?? appearance.cornerRadius, 6), 28))
        let expandedGridCornerRadius = min(max(cornerRadius, LiquidGlassTokens.Radius.lg), LiquidGlassTokens.Radius.xl2)
        let concentricInset = min(metrics.panelInsets.top, metrics.panelInsets.left)
        let selectionCornerRadius = CGFloat(
            min(max(scheme.hilitedCornerRadius ?? Double(max(6, cornerRadius - concentricInset)), 4), 24)
        )

        let colorSpace = scheme.colorSpace
        let rawBorderColor = scheme.borderColor.map { nsColor(from: $0, space: colorSpace) }

        var effectiveGlassStyle = glassStyle
        var glassTintColor: NSColor?
        var separatedTintOverlayColor: NSColor?
        var solidFallbackBackgroundColor: NSColor?
        let faithfulBackgroundColor: NSColor?
        let faithfulBorderColor: NSColor?
        let faithfulBorderWidth: CGFloat
        let usesNativeGlassDepthOverlay: Bool

        switch appearance.squirrelBlendMode {
        case .glassTint:
            faithfulBackgroundColor = nil
            faithfulBorderColor = nil
            faithfulBorderWidth = 0
            if reduceTransparency {
                effectiveGlassStyle = .regular
                glassTintColor = nil
                separatedTintOverlayColor = nil
                usesNativeGlassDepthOverlay = false
                if let backRGBA = scheme.backColor {
                    solidFallbackBackgroundColor = nsColor(
                        from: RGBAColor(r: backRGBA.r, g: backRGBA.g, b: backRGBA.b, a: 0.98),
                        space: colorSpace
                    )
                } else {
                    solidFallbackBackgroundColor = adaptiveSolidFallbackColor()
                }
            } else if let backRGBA = scheme.backColor {
                // Honor Duoasa macOS 27 separatesTint: never pass near-black colors into .regular.tint()
                // (paint dark tint wash underneath .clear glass instead to prevent muddy compositing).
                let luminance = 0.2126 * backRGBA.r + 0.7152 * backRGBA.g + 0.0722 * backRGBA.b
                if luminance < 0.28 {
                    effectiveGlassStyle = .clear
                    glassTintColor = nil
                    let overlayAlpha = min(max(backRGBA.a * 0.56, 0.34), 0.58)
                    separatedTintOverlayColor = nsColor(
                        from: RGBAColor(r: backRGBA.r, g: backRGBA.g, b: backRGBA.b, a: overlayAlpha),
                        space: colorSpace
                    )
                } else {
                    let tintAlpha = min(max(backRGBA.a * 0.34, 0.14), 0.36)
                    glassTintColor = nsColor(
                        from: RGBAColor(r: backRGBA.r, g: backRGBA.g, b: backRGBA.b, a: tintAlpha),
                        space: colorSpace
                    )
                }
                usesNativeGlassDepthOverlay = true
            } else {
                glassTintColor = nil
                usesNativeGlassDepthOverlay = true
            }

        case .faithful:
            glassTintColor = nil
            separatedTintOverlayColor = nil
            solidFallbackBackgroundColor = nil
            if let backRGBA = scheme.backColor {
                let alpha = reduceTransparency ? 1.0 : backRGBA.a
                faithfulBackgroundColor = nsColor(
                    from: RGBAColor(r: backRGBA.r, g: backRGBA.g, b: backRGBA.b, a: alpha),
                    space: colorSpace
                )
            } else {
                faithfulBackgroundColor = NSColor.windowBackgroundColor
            }
            faithfulBorderColor = rawBorderColor
            faithfulBorderWidth = increaseContrast ? 1.0 : 0.75
            usesNativeGlassDepthOverlay = false
        }

        let faithfulFallbackTextColor: NSColor = {
            if let back = scheme.backColor, back.a > 0.45 {
                let luminance = 0.2126 * back.r + 0.7152 * back.g + 0.0722 * back.b
                return luminance < 0.45 ? NSColor(white: 0.96, alpha: 1.0) : NSColor(white: 0.10, alpha: 1.0)
            }
            return .labelColor
        }()

        let candidateColor = scheme.candidateTextColor.map { nsColor(from: $0, space: colorSpace) }
            ?? scheme.textColor.map { nsColor(from: $0, space: colorSpace) }
            ?? faithfulFallbackTextColor

        let selectionFill = scheme.hilitedCandidateBackColor.map { nsColor(from: $0, space: colorSpace) }
            ?? NSColor.controlAccentColor.withAlphaComponent(0.90)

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

        let selectionShadow = scheme.hilitedCandidateBackColor != nil
            ? NSColor.black.withAlphaComponent(0.18)
            : NSColor.controlAccentColor.withAlphaComponent(0.26)

        let usesGlassTextShadow = !reduceTransparency && (appearance.squirrelBlendMode == .glassTint)
        let highlightedUsesGlassTextShadow = usesGlassTextShadow && (scheme.hilitedCandidateBackColor == nil)

        return ResolvedGlassTheme(
            glassStyle: effectiveGlassStyle,
            glassTintColor: glassTintColor,
            separatedTintOverlayColor: separatedTintOverlayColor,
            solidFallbackBackgroundColor: solidFallbackBackgroundColor,
            faithfulBackgroundColor: faithfulBackgroundColor,
            faithfulBorderColor: faithfulBorderColor,
            faithfulBorderWidth: faithfulBorderWidth,
            reduceTransparency: reduceTransparency,
            increaseContrast: increaseContrast,
            isClearGlass: !reduceTransparency && (effectiveGlassStyle == .clear),
            usesNativeGlassDepthOverlay: usesNativeGlassDepthOverlay,
            usesGlassTextShadow: usesGlassTextShadow,
            highlightedUsesGlassTextShadow: highlightedUsesGlassTextShadow,
            cornerRadius: cornerRadius,
            expandedGridCornerRadius: expandedGridCornerRadius,
            selectionCornerRadius: selectionCornerRadius,
            selectionFillColor: selectionFill,
            selectionBorderColor: increaseContrast ? highlightedCandidateColor.withAlphaComponent(0.30) : nil,
            selectionBorderWidth: increaseContrast ? 0.75 : 0.5,
            selectionShadowColor: selectionShadow,
            selectionShadowRadius: 4.0,
            selectionShadowOffset: CGSize(width: 0, height: -1.5),
            selectionUsesSpecularSheen: !reduceTransparency && (appearance.squirrelBlendMode == .glassTint),
            hoverFillColor: candidateColor.withAlphaComponent(increaseContrast ? 0.14 : 0.08),
            preeditTextColor: preeditColor,
            preeditHighlightedColor: preeditHighlightColor,
            separatorColor: candidateColor.withAlphaComponent(increaseContrast ? 0.24 : 0.10),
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
