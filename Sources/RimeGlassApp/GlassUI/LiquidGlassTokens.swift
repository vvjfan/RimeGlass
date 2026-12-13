import AppKit
import QuartzCore
import SwiftUI

// MARK: - Canonical Design Tokens (Duoasa/Liquid-Glass-Design-Spec)

enum LiquidGlassTokens {
    enum Radius {
        static let xs: CGFloat = 8
        static let sm: CGFloat = 10
        static let md: CGFloat = 12
        static let lg: CGFloat = 14
        static let xl: CGFloat = 16
        static let xl2: CGFloat = 22
        static let xl3: CGFloat = 24
        static let xl4: CGFloat = 26
        static let full: CGFloat = 9999
    }

    enum Space {
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s2_5: CGFloat = 10
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s5: CGFloat = 20
        static let s6: CGFloat = 24
        static let s8: CGFloat = 32
    }

    enum ControlHeight {
        static let xs: CGFloat = 20
        static let sm: CGFloat = 28
        static let md: CGFloat = 36
        static let lg: CGFloat = 44
    }

    enum IconSize {
        static let dot: CGFloat = 6
        static let sm: CGFloat = 16
        static let md: CGFloat = 20
        static let lg: CGFloat = 28
        static let aboutAppIcon: CGFloat = 68
    }

    enum Window {
        static let settingsWidth: CGFloat = 840
        static let settingsMinWidth: CGFloat = 780
        static let settingsHeight: CGFloat = 680
        static let settingsMinHeight: CGFloat = 620
        static let sidebarMinWidth: CGFloat = 180
        static let sidebarIdealWidth: CGFloat = 196
        static let sidebarMaxWidth: CGFloat = 224
        static let contentMaxWidth: CGFloat = 600
    }

    enum Accent {
        static let blue = Color(red: 0.36, green: 0.58, blue: 0.98)
        static let emerald = Color(red: 0.30, green: 0.86, blue: 0.56)
        static let emeraldGlassTint = Color(red: 0.18, green: 0.86, blue: 0.48).opacity(0.40)
        static let emeraldSolidFallback = Color(red: 0x29 / 255.0, green: 0xB8 / 255.0, blue: 0x6B / 255.0)
        static let amber = Color(red: 0.98, green: 0.75, blue: 0.32)
        static let violet = Color(red: 0.68, green: 0.56, blue: 1.00)
        static let cyan = Color(red: 0.32, green: 0.82, blue: 0.92)
        static let coral = Color(red: 1.00, green: 0.48, blue: 0.46)
    }

    enum NSAccent {
        static let blue = NSColor(srgbRed: 0.36, green: 0.58, blue: 0.98, alpha: 1.0)
        static let emerald = NSColor(srgbRed: 0.30, green: 0.86, blue: 0.56, alpha: 1.0)
        static let amber = NSColor(srgbRed: 0.98, green: 0.75, blue: 0.32, alpha: 1.0)
        static let violet = NSColor(srgbRed: 0.68, green: 0.56, blue: 1.00, alpha: 1.0)
        static let cyan = NSColor(srgbRed: 0.32, green: 0.82, blue: 0.92, alpha: 1.0)
        static let coral = NSColor(srgbRed: 1.00, green: 0.48, blue: 0.46, alpha: 1.0)
    }

    enum Glass {
        static let groupSpacing: CGFloat = 10
        static let textShadowDarkAlpha: CGFloat = 0.32
        static let textShadowLightAlpha: CGFloat = 0.45
        static let textShadowRadius: CGFloat = 2.0
        static let textShadowOffsetY: CGFloat = 0.5
        static let islandFloorTintDefault: CGFloat = 0.18
    }

    enum Motion {
        static let hoverDuration: Double = 0.14
        static let hoverScale: CGFloat = 1.01
        static let pressDuration: Double = 0.09
        static let pressScale: CGFloat = 0.985
        static let iconHoverDuration: Double = 0.12
        static let iconHoverScale: CGFloat = 1.04
        static let iconPressDuration: Double = 0.08
        static let iconPressScale: CGFloat = 0.96
        static let numericSpring = Animation.spring(response: 0.28, dampingFraction: 0.84)
        static let disclosure = Animation.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.24)
    }

    static func concentricRadius(outer: CGFloat, inset: CGFloat, minimum: CGFloat = Radius.xs) -> CGFloat {
        max(minimum, outer - inset)
    }
}

// MARK: - AppKit Glass Optical & Typography Helpers

@MainActor
enum GlassTextShadowHelper {
    static func makeShadow(for appearance: NSAppearance, enabled: Bool) -> NSShadow? {
        guard enabled else { return nil }
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let shadow = NSShadow()
        shadow.shadowBlurRadius = LiquidGlassTokens.Glass.textShadowRadius
        shadow.shadowOffset = NSSize(width: 0, height: -LiquidGlassTokens.Glass.textShadowOffsetY)
        shadow.shadowColor = isDark
            ? NSColor.black.withAlphaComponent(LiquidGlassTokens.Glass.textShadowDarkAlpha)
            : NSColor.white.withAlphaComponent(LiquidGlassTokens.Glass.textShadowLightAlpha)
        return shadow
    }
}

/// Renders a continuous top-lit optical perimeter rim without intercepting mouse events.
@MainActor
final class TopLitRimOverlayView: NSView {
    private let gradientLayer = CAGradientLayer()
    private let strokeMaskLayer = CAShapeLayer()

    private var cornerRadius: CGFloat = LiquidGlassTokens.Radius.xl
    private var lineWidth: CGFloat = 0.75
    private var customBorderColor: NSColor?
    private var increaseContrast: Bool = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        gradientLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        gradientLayer.locations = [0.0, 0.48, 1.0]

        strokeMaskLayer.fillColor = nil
        strokeMaskLayer.strokeColor = NSColor.white.cgColor
        gradientLayer.mask = strokeMaskLayer

        layer?.addSublayer(gradientLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func layout() {
        super.layout()
        updateGeometryAndColors()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateGeometryAndColors()
    }

    func configure(
        cornerRadius: CGFloat,
        increaseContrast: Bool,
        customBorderColor: NSColor? = nil,
        customBorderWidth: CGFloat? = nil
    ) {
        self.cornerRadius = cornerRadius
        self.increaseContrast = increaseContrast
        self.customBorderColor = customBorderColor
        if let customBorderWidth {
            self.lineWidth = customBorderWidth
        } else {
            self.lineWidth = increaseContrast ? 1.0 : 0.75
        }
        updateGeometryAndColors()
    }

    private func updateGeometryAndColors() {
        guard let rootLayer = layer else { return }
        if gradientLayer.superlayer !== rootLayer {
            rootLayer.addSublayer(gradientLayer)
        }

        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        rootLayer.contentsScale = scale
        gradientLayer.contentsScale = scale
        strokeMaskLayer.contentsScale = scale
        gradientLayer.frame = bounds
        strokeMaskLayer.frame = bounds

        let inset = lineWidth / 2.0
        let strokeRect = bounds.insetBy(dx: inset, dy: inset)
        if strokeRect.width > 1 && strokeRect.height > 1 {
            let maxCorner = min(strokeRect.width, strokeRect.height) / 2.0
            let effectiveRadius = min(max(0, cornerRadius - inset), maxCorner)
            let bezier = NSBezierPath(roundedRect: strokeRect, xRadius: effectiveRadius, yRadius: effectiveRadius)
            strokeMaskLayer.path = bezier.cgPath
            strokeMaskLayer.lineWidth = lineWidth
        } else {
            strokeMaskLayer.path = nil
        }

        effectiveAppearance.performAsCurrentDrawingAppearance {
            if let custom = customBorderColor {
                let cg = custom.cgColor
                gradientLayer.colors = [cg, cg, cg]
                return
            }

            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            if isDark {
                if increaseContrast {
                    gradientLayer.colors = [
                        NSColor.white.withAlphaComponent(0.44).cgColor,
                        NSColor.white.withAlphaComponent(0.20).cgColor,
                        NSColor.white.withAlphaComponent(0.08).cgColor
                    ]
                } else {
                    gradientLayer.colors = [
                        NSColor.white.withAlphaComponent(0.24).cgColor,
                        NSColor.white.withAlphaComponent(0.08).cgColor,
                        NSColor.white.withAlphaComponent(0.04).cgColor
                    ]
                }
            } else {
                // On light & pure #FFFFFF backgrounds, use an optical cool-slate hairline gradient
                // while inner specular highlight is painted by depthVeilLayer.
                let baseRed: CGFloat = 0.06
                let baseGreen: CGFloat = 0.09
                let baseBlue: CGFloat = 0.16
                if increaseContrast {
                    gradientLayer.colors = [
                        NSColor(srgbRed: baseRed, green: baseGreen, blue: baseBlue, alpha: 0.22).cgColor,
                        NSColor(srgbRed: baseRed, green: baseGreen, blue: baseBlue, alpha: 0.26).cgColor,
                        NSColor(srgbRed: baseRed, green: baseGreen, blue: baseBlue, alpha: 0.32).cgColor
                    ]
                } else {
                    gradientLayer.colors = [
                        NSColor(srgbRed: baseRed, green: baseGreen, blue: baseBlue, alpha: 0.09).cgColor,
                        NSColor(srgbRed: baseRed, green: baseGreen, blue: baseBlue, alpha: 0.13).cgColor,
                        NSColor(srgbRed: baseRed, green: baseGreen, blue: baseBlue, alpha: 0.17).cgColor
                    ]
                }
            }
        }

        CATransaction.commit()
    }
}

// MARK: - SwiftUI Liquid Glass Components

@MainActor
struct LiquidGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = LiquidGlassTokens.Glass.groupSpacing, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        GlassEffectContainer(spacing: spacing) {
            content()
        }
    }
}

@MainActor
struct LiquidGlassHairlineDivider: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    let horizontalInset: CGFloat

    init(horizontalInset: CGFloat = 0) {
        self.horizontalInset = horizontalInset
    }

    var body: some View {
        Rectangle()
            .fill(dividerColor)
            .frame(height: 0.5)
            .padding(.horizontal, horizontalInset)
    }

    private var dividerColor: Color {
        if contrast == .increased {
            return colorScheme == .dark
                ? Color.white.opacity(0.28)
                : Color.black.opacity(0.24)
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.07)
            : Color.black.opacity(0.08)
    }
}

@MainActor
struct LiquidGlassSectionCard<HeaderAccessory: View, Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let title: String?
    let systemImage: String?
    @ViewBuilder let headerAccessory: () -> HeaderAccessory
    @ViewBuilder let content: () -> Content

    init(
        _ title: String? = nil,
        systemImage: String? = nil,
        @ViewBuilder headerAccessory: @escaping () -> HeaderAccessory,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.headerAccessory = headerAccessory
        self.content = content
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LiquidGlassTokens.Radius.lg, style: .continuous)

        VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
            if let title, !title.isEmpty {
                HStack(spacing: LiquidGlassTokens.Space.s2) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(LiquidGlassTokens.Accent.blue)
                    }
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer(minLength: LiquidGlassTokens.Space.s2)
                    headerAccessory()
                }
            }

            content()
        }
        .padding(LiquidGlassTokens.Space.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardFill, in: shape)
        .overlay(
            shape.strokeBorder(cardBorderColor, lineWidth: contrast == .increased ? 0.75 : 0.5)
        )
    }

    private var cardFill: Color {
        if colorScheme == .dark {
            return Color.black.opacity(reduceTransparency ? 0.40 : 0.22)
        } else {
            return Color(nsColor: .controlBackgroundColor).opacity(reduceTransparency ? 1.0 : 0.86)
        }
    }

    private var cardBorderColor: Color {
        if contrast == .increased {
            return colorScheme == .dark
                ? Color.white.opacity(0.30)
                : Color(red: 0.06, green: 0.09, blue: 0.16).opacity(0.28)
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.07)
            : Color.black.opacity(0.08)
    }
}

extension LiquidGlassSectionCard where HeaderAccessory == EmptyView {
    init(
        _ title: String? = nil,
        systemImage: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            title,
            systemImage: systemImage,
            headerAccessory: { EmptyView() },
            content: content
        )
    }
}

@MainActor
struct LiquidGlassStatusPill: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let text: String
    let dotColor: Color

    init(_ text: String, dotColor: Color = LiquidGlassTokens.Accent.blue) {
        self.text = text
        self.dotColor = dotColor
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LiquidGlassTokens.Radius.sm, style: .continuous)

        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: LiquidGlassTokens.IconSize.dot, height: LiquidGlassTokens.IconSize.dot)
                .shadow(color: dotColor.opacity(0.65), radius: 3)

            Text(text)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.92) : .primary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, LiquidGlassTokens.Space.s2_5)
        .frame(height: LiquidGlassTokens.ControlHeight.sm)
        .background(pillBackground, in: shape)
        .overlay(
            shape.strokeBorder(pillBorderColor, lineWidth: 0.5)
        )
    }

    private var pillBackground: Color {
        if colorScheme == .dark {
            return Color.black.opacity(reduceTransparency ? 0.40 : 0.24)
        } else {
            return Color.black.opacity(reduceTransparency ? 0.09 : 0.05)
        }
    }

    private var pillBorderColor: Color {
        if contrast == .increased {
            return colorScheme == .dark ? Color.white.opacity(0.30) : Color.black.opacity(0.28)
        }
        return colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08)
    }
}

@MainActor
struct LiquidGlassMicroBadge: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let text: String
    let glassTint: Color
    let solidFallback: Color

    init(
        _ text: String,
        tint: Color = LiquidGlassTokens.Accent.emeraldGlassTint,
        solidFallback: Color = LiquidGlassTokens.Accent.emeraldSolidFallback
    ) {
        self.text = text
        self.glassTint = tint
        self.solidFallback = solidFallback
    }

    var body: some View {
        let shape = Capsule(style: .continuous)
        let label = Text(text)
            .font(.system(size: 10, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(Color.white.opacity(0.96))
            .lineLimit(1)
            .padding(.horizontal, LiquidGlassTokens.Space.s2)
            .frame(height: LiquidGlassTokens.ControlHeight.xs)

        Group {
            if reduceTransparency {
                label
                    .background(solidFallback, in: shape)
            } else {
                label
                    .glassEffect(.clear.tint(glassTint), in: shape)
            }
        }
        .overlay {
            if contrast == .increased {
                shape.strokeBorder(Color.white.opacity(0.36), lineWidth: 0.5)
            }
        }
    }
}

@MainActor
struct VisualChoiceTile<Preview: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let subtitle: String?
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder let preview: () -> Preview

    @State private var isHovered = false
    @State private var isPressed = false

    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void,
        @ViewBuilder preview: @escaping () -> Preview
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.action = action
        self.preview = preview
    }

    var body: some View {
        let outerShape = RoundedRectangle(cornerRadius: LiquidGlassTokens.Radius.sm, style: .continuous)
        let innerShape = RoundedRectangle(cornerRadius: LiquidGlassTokens.Radius.xs, style: .continuous)

        Button(action: action) {
            VStack(spacing: 6) {
                preview()
                    .frame(height: 52)
                    .frame(maxWidth: .infinity)
                    .clipShape(innerShape)
                    .padding(3)
                    .background(tileBackdrop, in: outerShape)
                    .overlay(
                        outerShape.strokeBorder(borderColor, lineWidth: borderWidth)
                    )

                VStack(spacing: 1) {
                    Text(title)
                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 10, weight: .regular))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .contentShape(Rectangle())
            .scaleEffect(effectiveScale)
            .animation(scaleAnimation, value: isHovered)
            .animation(scaleAnimation, value: isPressed)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }

    private var tileBackdrop: Color {
        if colorScheme == .dark {
            return isSelected ? Color.white.opacity(0.06) : Color.black.opacity(0.18)
        }
        return isSelected ? Color.white.opacity(0.85) : Color.black.opacity(0.03)
    }

    private var borderColor: Color {
        if isSelected {
            return LiquidGlassTokens.Accent.blue
        }
        if contrast == .increased {
            return colorScheme == .dark ? Color.white.opacity(0.30) : Color.black.opacity(0.28)
        }
        return isHovered
            ? Color.primary.opacity(0.24)
            : (colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.10))
    }

    private var borderWidth: CGFloat {
        isSelected ? 1.5 : 0.5
    }

    private var effectiveScale: CGFloat {
        guard !reduceMotion else { return 1.0 }
        if isPressed { return LiquidGlassTokens.Motion.pressScale }
        if isHovered { return LiquidGlassTokens.Motion.hoverScale }
        return 1.0
    }

    private var scaleAnimation: Animation? {
        guard !reduceMotion else { return nil }
        return isPressed
            ? .easeOut(duration: LiquidGlassTokens.Motion.pressDuration)
            : .easeOut(duration: LiquidGlassTokens.Motion.hoverDuration)
    }
}

@MainActor
struct LiquidGlassActionButtonStyle: ButtonStyle {
    enum Variant {
        case prominent
        case secondary
        case destructive
    }

    let variant: Variant
    let controlHeight: CGFloat
    let cornerRadius: CGFloat

    init(
        _ variant: Variant = .secondary,
        height: CGFloat = LiquidGlassTokens.ControlHeight.sm,
        cornerRadius: CGFloat = LiquidGlassTokens.Radius.sm
    ) {
        self.variant = variant
        self.controlHeight = height
        self.cornerRadius = cornerRadius
    }

    func makeBody(configuration: Configuration) -> some View {
        LiquidGlassActionButtonBody(
            configuration: configuration,
            variant: variant,
            controlHeight: controlHeight,
            cornerRadius: cornerRadius
        )
    }
}

@MainActor
private struct LiquidGlassActionButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let configuration: ButtonStyleConfiguration
    let variant: LiquidGlassActionButtonStyle.Variant
    let controlHeight: CGFloat
    let cornerRadius: CGFloat

    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let label = configuration.label
            .font(.system(size: controlHeight >= 36 ? 13 : 12, weight: variant == .prominent ? .semibold : .medium))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, controlHeight >= 36 ? LiquidGlassTokens.Space.s4 : LiquidGlassTokens.Space.s3)
            .frame(height: controlHeight)
            .contentShape(shape)

        Group {
            if reduceTransparency {
                label
                    .background(solidFillColor, in: shape)
            } else {
                switch variant {
                case .prominent:
                    label
                        .glassEffect(.regular.tint(LiquidGlassTokens.Accent.blue.opacity(prominentTintOpacity)).interactive(isEnabled), in: shape)
                case .secondary:
                    label
                        .glassEffect(.regular.interactive(isEnabled), in: shape)
                case .destructive:
                    label
                        .glassEffect(.regular.tint(LiquidGlassTokens.Accent.coral.opacity(destructiveTintOpacity)).interactive(isEnabled), in: shape)
                }
            }
        }
        .overlay {
            if contrast == .increased || reduceTransparency {
                shape.strokeBorder(strokeColor, lineWidth: contrast == .increased ? 0.75 : 0.5)
            }
        }
        .opacity(isEnabled ? 1.0 : 0.45)
        .scaleEffect(effectiveScale)
        .animation(scaleAnimation, value: isHovered)
        .animation(scaleAnimation, value: configuration.isPressed)
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private var prominentTintOpacity: Double {
        if configuration.isPressed { return 0.78 }
        if isHovered { return 0.64 }
        return 0.56
    }

    private var destructiveTintOpacity: Double {
        if configuration.isPressed { return 0.45 }
        if isHovered { return 0.34 }
        return 0.24
    }

    private var foregroundColor: Color {
        switch variant {
        case .prominent:
            return .white
        case .secondary:
            return .primary
        case .destructive:
            return LiquidGlassTokens.Accent.coral
        }
    }

    private var solidFillColor: Color {
        switch variant {
        case .prominent:
            return LiquidGlassTokens.Accent.blue
        case .secondary:
            return colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
        case .destructive:
            return LiquidGlassTokens.Accent.coral.opacity(0.22)
        }
    }

    private var strokeColor: Color {
        if contrast == .increased {
            return colorScheme == .dark ? Color.white.opacity(0.32) : Color.black.opacity(0.28)
        }
        return colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.10)
    }

    private var effectiveScale: CGFloat {
        guard !reduceMotion, isEnabled else { return 1.0 }
        if configuration.isPressed { return LiquidGlassTokens.Motion.pressScale }
        if isHovered { return LiquidGlassTokens.Motion.hoverScale }
        return 1.0
    }

    private var scaleAnimation: Animation? {
        guard !reduceMotion else { return nil }
        return configuration.isPressed
            ? .easeOut(duration: LiquidGlassTokens.Motion.pressDuration)
            : .easeOut(duration: LiquidGlassTokens.Motion.hoverDuration)
    }
}

@MainActor
struct LiquidGlassKeycap: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    let keys: String

    init(_ keys: String) {
        self.keys = keys
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LiquidGlassTokens.Radius.xs, style: .continuous)
        Text(keys)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05),
                in: shape
            )
            .overlay(
                shape.strokeBorder(
                    colorScheme == .dark
                        ? Color.white.opacity(contrast == .increased ? 0.30 : 0.14)
                        : Color.black.opacity(contrast == .increased ? 0.28 : 0.12),
                    lineWidth: 0.5
                )
            )
    }
}
