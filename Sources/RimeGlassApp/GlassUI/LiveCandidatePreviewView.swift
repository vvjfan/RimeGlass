import Cocoa
import QuartzCore
import RimeGlassBridge
import RimeGlassCore

enum PreviewBackdropStyle: String, CaseIterable, Identifiable {
    case whiteDocument = "纯白文档"
    case lightWallpaper = "浅色壁纸"
    case darkDesktop = "深色桌面"

    var id: String { rawValue }
}

@MainActor
private final class TahoeBackdropView: NSView {
    var style: PreviewBackdropStyle = .whiteDocument {
        didSet {
            if style != oldValue {
                needsDisplay = true
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let rect = bounds

        switch style {
        case .whiteDocument:
            NSColor.white.setFill()
            rect.fill()

            // Crisp document lines + typing caret (zero opaque veil) to evaluate pure #FFFFFF elevation
            let docLineColor = NSColor(srgbRed: 0.06, green: 0.09, blue: 0.16, alpha: 0.055)
            docLineColor.setFill()
            for i in 0..<4 {
                let y = rect.height * (0.18 + CGFloat(i) * 0.19)
                let width = rect.width * (0.52 + CGFloat((i * 19) % 30) / 100.0)
                let barRect = NSRect(x: 24, y: y, width: width, height: 6)
                NSBezierPath(roundedRect: barRect, xRadius: 3, yRadius: 3).fill()
            }

            let caretRect = NSRect(x: round(rect.width * 0.24), y: rect.height - 22, width: 2, height: 14)
            LiquidGlassTokens.NSAccent.blue.withAlphaComponent(0.85).setFill()
            NSBezierPath(roundedRect: caretRect, xRadius: 1, yRadius: 1).fill()

        case .lightWallpaper:
            // Un-dimmed original-luminance sunlit sky + glacier cyan & amber Silk orbs so Liquid Glass refracts cleanly
            let colors = [
                NSColor(srgbRed: 0.72, green: 0.87, blue: 0.98, alpha: 1.0),
                NSColor(srgbRed: 0.85, green: 0.92, blue: 0.99, alpha: 1.0),
                NSColor(srgbRed: 0.84, green: 0.83, blue: 0.98, alpha: 1.0)
            ]
            NSGradient(colors: colors)?.draw(in: rect, angle: -24)
            drawRadialGlow(
                center: NSPoint(x: rect.width * 0.20, y: rect.height * 0.72),
                radius: max(rect.width, rect.height) * 0.48,
                color: LiquidGlassTokens.NSAccent.cyan.withAlphaComponent(0.45)
            )
            drawRadialGlow(
                center: NSPoint(x: rect.width * 0.80, y: rect.height * 0.28),
                radius: max(rect.width, rect.height) * 0.44,
                color: LiquidGlassTokens.NSAccent.amber.withAlphaComponent(0.36)
            )
            drawSubtleDocumentLines(in: rect, color: NSColor.black.withAlphaComponent(0.05))

        case .darkDesktop:
            // Obsidian-sapphire canvas matching Duoasa auroraPresets.brandBlue (zero flat black wash)
            let colors = [
                NSColor(srgbRed: 0.04, green: 0.07, blue: 0.14, alpha: 1.0),
                NSColor(srgbRed: 0.07, green: 0.12, blue: 0.24, alpha: 1.0),
                NSColor(srgbRed: 0.09, green: 0.10, blue: 0.22, alpha: 1.0)
            ]
            NSGradient(colors: colors)?.draw(in: rect, angle: -24)
            drawRadialGlow(
                center: NSPoint(x: rect.width * 0.22, y: rect.height * 0.74),
                radius: max(rect.width, rect.height) * 0.46,
                color: NSColor(srgbRed: 0.15, green: 0.39, blue: 0.92, alpha: 0.48)
            )
            drawRadialGlow(
                center: NSPoint(x: rect.width * 0.52, y: rect.height * 0.52),
                radius: max(rect.width, rect.height) * 0.38,
                color: NSColor(srgbRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.30)
            )
            drawRadialGlow(
                center: NSPoint(x: rect.width * 0.80, y: rect.height * 0.26),
                radius: max(rect.width, rect.height) * 0.44,
                color: NSColor(srgbRed: 0.31, green: 0.27, blue: 0.90, alpha: 0.36)
            )
            drawSubtleDocumentLines(in: rect, color: NSColor.white.withAlphaComponent(0.08))
        }
    }

    private func drawSubtleDocumentLines(in rect: NSRect, color: NSColor) {
        color.setFill()
        for i in 0..<4 {
            let y = rect.height * (0.20 + CGFloat(i) * 0.18)
            let width = rect.width * (0.48 + CGFloat((i * 17) % 28) / 100.0)
            let barRect = NSRect(x: 24, y: y, width: width, height: 6)
            NSBezierPath(roundedRect: barRect, xRadius: 3, yRadius: 3).fill()
        }
    }

    private func drawRadialGlow(center: NSPoint, radius: CGFloat, color: NSColor) {
        guard let glow = NSGradient(colors: [color, color.withAlphaComponent(0.0)]) else { return }
        glow.draw(
            fromCenter: center,
            radius: 0,
            toCenter: center,
            radius: radius,
            options: []
        )
    }
}

@MainActor
final class LiveCandidatePreviewView: NSView {
    private let backdropView = TahoeBackdropView(frame: .zero)
    private let shadowWrapperView = NSView(frame: .zero)
    private let glassContainer: NSGlassEffectContainerView
    private let glassView: NSGlassEffectView
    private let contentHostView = PanelContentHostView(frame: .zero)

    private var currentAppearance: AppearanceConfiguration
    private var currentBackdropStyle: PreviewBackdropStyle
    private var currentPreviewCornerRadius: CGFloat = 18
    private var selectedIndex: Int = 0
    private var hasRenderedOnce = false

    private static let sampleCandidates: [RimeCandidateItem] = [
        RimeCandidateItem(index: 0, text: "璃韵", comment: "lí yùn"),
        RimeCandidateItem(index: 1, text: "梨园", comment: nil),
        RimeCandidateItem(index: 2, text: "理想", comment: nil),
        RimeCandidateItem(index: 3, text: "力士", comment: nil),
        RimeCandidateItem(index: 4, text: "RimeGlass", comment: "App")
    ]

    init(appearance: AppearanceConfiguration, backdropStyle: PreviewBackdropStyle = .whiteDocument) {
        self.currentAppearance = appearance
        self.currentBackdropStyle = backdropStyle
        let initialFrame = NSRect(x: 0, y: 0, width: 460, height: 112)
        self.glassContainer = NSGlassEffectContainerView(frame: initialFrame)
        self.glassView = NSGlassEffectView(frame: initialFrame)
        super.init(frame: initialFrame)

        wantsLayer = true
        layer?.cornerRadius = LiquidGlassTokens.Radius.xl2
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        updateFrameBorder()

        backdropView.style = backdropStyle
        backdropView.frame = bounds
        addSubview(backdropView)

        shadowWrapperView.wantsLayer = true
        shadowWrapperView.layer?.masksToBounds = false
        addSubview(shadowWrapperView)

        glassContainer.spacing = LiquidGlassTokens.Glass.groupSpacing
        glassView.contentView = contentHostView
        glassContainer.contentView = glassView
        shadowWrapperView.addSubview(glassContainer)

        contentHostView.onEffectiveAppearanceDidChange = { [weak self] in
            self?.renderPreview(animated: false)
        }

        apply(appearance: appearance, backdropStyle: backdropStyle)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        contentHostView.layoutSubtreeIfNeeded()
        let contentHeight = ceil(contentHostView.fittingSize.height)
        let minHeight: CGFloat = switch currentAppearance.layoutMode {
        case .vertical:
            212
        case .horizontal:
            currentAppearance.preeditMode == .panel ? 132 : 106
        }
        return NSSize(width: NSView.noIntrinsicMetric, height: max(minHeight, contentHeight + 38))
    }

    override func layout() {
        super.layout()
        backdropView.frame = bounds

        contentHostView.layoutSubtreeIfNeeded()
        let fittingSize = contentHostView.fittingSize
        let availableWidth = max(120, bounds.width - 32)
        let availableHeight = max(36, bounds.height - 24)
        let targetSize = NSSize(
            width: min(availableWidth, max(120, ceil(fittingSize.width))),
            height: min(availableHeight, max(36, ceil(fittingSize.height)))
        )

        let origin = NSPoint(
            x: round((bounds.width - targetSize.width) / 2.0),
            y: round((bounds.height - targetSize.height) / 2.0)
        )
        shadowWrapperView.frame = NSRect(origin: origin, size: targetSize)
        glassContainer.frame = NSRect(origin: .zero, size: targetSize)
        glassView.frame = NSRect(origin: .zero, size: targetSize)
        glassContainer.layoutSubtreeIfNeeded()
        updatePreviewShadow(size: targetSize, cornerRadius: currentPreviewCornerRadius)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateFrameBorder()
        backdropView.needsDisplay = true
        renderPreview(animated: false)
        updatePreviewShadow(size: shadowWrapperView.bounds.size, cornerRadius: currentPreviewCornerRadius)
    }

    func apply(appearance: AppearanceConfiguration, backdropStyle: PreviewBackdropStyle) {
        let didLayoutModeChange = currentAppearance.layoutMode != appearance.layoutMode
            || currentAppearance.preeditMode != appearance.preeditMode
            || currentAppearance.density != appearance.density
            || currentAppearance.fontSize != appearance.fontSize
            || currentBackdropStyle != backdropStyle

        currentAppearance = appearance
        currentBackdropStyle = backdropStyle
        backdropView.style = backdropStyle

        self.appearance = (backdropStyle == .darkDesktop)
            ? NSAppearance(named: .darkAqua)
            : NSAppearance(named: .aqua)

        updateFrameBorder()
        renderPreview(animated: hasRenderedOnce && !didLayoutModeChange)
        hasRenderedOnce = true
        invalidateIntrinsicContentSize()
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    private func renderPreview(animated: Bool) {
        let theme = GlassThemeRenderer.resolve(appearance: currentAppearance)
        currentPreviewCornerRadius = theme.cornerRadius
        let showsPreedit = theme.preeditMode == .panel
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let shouldAnimate = animated && !reduceMotion

        let mode: PanelContentHostView.Mode = theme.layoutMode == .vertical ? .vertical : .horizontal

        glassView.style = theme.glassStyle
        glassView.tintColor = theme.reduceTransparency ? nil : theme.glassTintColor
        glassView.cornerRadius = theme.cornerRadius

        contentHostView.applySurface(theme: theme, cornerRadius: theme.cornerRadius)
        contentHostView.setActiveMode(mode, showsPreedit: showsPreedit)

        if showsPreedit {
            contentHostView.preeditHeaderView.configure(
                preedit: "li yun",
                caretPosition: 6,
                theme: theme,
                showsCollapseButton: false,
                onCollapse: nil
            )
        }

        let items = theme.layoutMode == .vertical
            ? Array(Self.sampleCandidates.prefix(4))
            : Self.sampleCandidates
        let activeIndex = max(0, min(selectedIndex, items.count - 1))

        let onSelect: (Int) -> Void = { [weak self] absIndex in
            guard let self else { return }
            self.selectedIndex = absIndex
            self.renderPreview(animated: true)
        }
        let onDelete: (Int) -> Void = { _ in }
        let onChangePage: (Bool) -> Void = { [weak self] backward in
            guard let self else { return }
            let count = items.count
            self.selectedIndex = backward
                ? (self.selectedIndex - 1 + count) % count
                : (self.selectedIndex + 1) % count
            self.renderPreview(animated: true)
        }

        switch mode {
        case .horizontal:
            contentHostView.horizontalView.configure(
                candidates: items,
                highlightedIndexOnPage: activeIndex,
                pageIndex: 0,
                isLastPage: false,
                canExpand: true,
                hasPreeditHeader: showsPreedit,
                theme: theme,
                animated: shouldAnimate,
                onSelect: onSelect,
                onDelete: onDelete,
                onChangePage: onChangePage,
                onExpand: {}
            )
        case .vertical:
            contentHostView.verticalView.configure(
                candidates: items,
                highlightedIndexOnPage: activeIndex,
                pageIndex: 0,
                isLastPage: false,
                canExpand: false,
                hasPreeditHeader: showsPreedit,
                theme: theme,
                animated: shouldAnimate,
                onSelect: onSelect,
                onDelete: onDelete,
                onChangePage: onChangePage,
                onExpand: {}
            )
        case .grid:
            break
        }

        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    private func updatePreviewShadow(size: NSSize, cornerRadius: CGFloat) {
        guard let shadowLayer = shadowWrapperView.layer, size.width > 0, size.height > 0 else { return }
        let isDark = currentBackdropStyle == .darkDesktop
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            shadowLayer.shadowColor = NSColor.black.withAlphaComponent(isDark ? 0.45 : 0.18).cgColor
        }
        shadowLayer.shadowOpacity = 1.0
        shadowLayer.shadowRadius = isDark ? 18 : 15
        shadowLayer.shadowOffset = CGSize(width: 0, height: isDark ? -7 : -5)
        let boundedRadius = min(cornerRadius, min(size.width, size.height) / 2.0)
        shadowLayer.shadowPath = CGPath(
            roundedRect: CGRect(origin: .zero, size: size),
            cornerWidth: boundedRadius,
            cornerHeight: boundedRadius,
            transform: nil
        )
        CATransaction.commit()
    }

    private func updateFrameBorder() {
        let increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        layer?.borderWidth = increaseContrast ? 1.0 : 0.5
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            if increaseContrast {
                layer?.borderColor = (isDark
                    ? NSColor.white.withAlphaComponent(0.30)
                    : NSColor(srgbRed: 0.06, green: 0.09, blue: 0.16, alpha: 0.28)).cgColor
            } else {
                layer?.borderColor = (isDark
                    ? NSColor.white.withAlphaComponent(0.10)
                    : NSColor(srgbRed: 0.06, green: 0.09, blue: 0.16, alpha: 0.10)).cgColor
            }
        }
    }
}
