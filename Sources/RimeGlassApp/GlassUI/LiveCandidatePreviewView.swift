import Cocoa
import QuartzCore
import RimeGlassBridge
import RimeGlassCore

@MainActor
private final class TahoeBackdropView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let rect = bounds

        let gradientColors: [NSColor] = if isDark {
            [
                NSColor(srgbRed: 0.07, green: 0.12, blue: 0.21, alpha: 1.0),
                NSColor(srgbRed: 0.11, green: 0.19, blue: 0.30, alpha: 1.0),
                NSColor(srgbRed: 0.13, green: 0.16, blue: 0.27, alpha: 1.0)
            ]
        } else {
            [
                NSColor(srgbRed: 0.80, green: 0.89, blue: 0.96, alpha: 1.0),
                NSColor(srgbRed: 0.87, green: 0.92, blue: 0.97, alpha: 1.0),
                NSColor(srgbRed: 0.84, green: 0.86, blue: 0.95, alpha: 1.0)
            ]
        }

        if let gradient = NSGradient(colors: gradientColors) {
            gradient.draw(in: rect, angle: -24)
        }

        drawRadialGlow(
            center: NSPoint(x: rect.width * 0.22, y: rect.height * 0.72),
            radius: max(rect.width, rect.height) * 0.45,
            color: isDark
                ? NSColor(srgbRed: 0.14, green: 0.56, blue: 0.68, alpha: 0.34)
                : NSColor(srgbRed: 0.24, green: 0.72, blue: 0.86, alpha: 0.30)
        )

        drawRadialGlow(
            center: NSPoint(x: rect.width * 0.78, y: rect.height * 0.28),
            radius: max(rect.width, rect.height) * 0.42,
            color: isDark
                ? NSColor(srgbRed: 0.48, green: 0.36, blue: 0.78, alpha: 0.28)
                : NSColor(srgbRed: 0.96, green: 0.68, blue: 0.42, alpha: 0.26)
        )

        // Subtle background strokes to make real Liquid Glass refraction clearly visible
        let lineColor = isDark
            ? NSColor.white.withAlphaComponent(0.07)
            : NSColor.black.withAlphaComponent(0.05)
        lineColor.setFill()
        let lineCount = 4
        for i in 0..<lineCount {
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
    private let glassContainer: NSGlassEffectContainerView
    private let glassView: NSGlassEffectView
    private let contentHostView = PanelContentHostView(frame: .zero)

    private var currentAppearance: AppearanceConfiguration
    private var selectedIndex: Int = 0
    private var hasRenderedOnce = false

    private static let sampleCandidates: [RimeCandidateItem] = [
        RimeCandidateItem(index: 0, text: "璃韵", comment: "lí yùn"),
        RimeCandidateItem(index: 1, text: "梨园", comment: nil),
        RimeCandidateItem(index: 2, text: "理想", comment: nil),
        RimeCandidateItem(index: 3, text: "力士", comment: nil),
        RimeCandidateItem(index: 4, text: "RimeGlass", comment: "App")
    ]

    init(appearance: AppearanceConfiguration) {
        self.currentAppearance = appearance
        let initialFrame = NSRect(x: 0, y: 0, width: 460, height: 112)
        self.glassContainer = NSGlassEffectContainerView(frame: initialFrame)
        self.glassView = NSGlassEffectView(frame: initialFrame)
        super.init(frame: initialFrame)

        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1.0
        updateFrameBorder()

        backdropView.frame = bounds
        addSubview(backdropView)

        glassContainer.spacing = 8
        glassView.contentView = contentHostView
        glassContainer.contentView = glassView
        addSubview(glassContainer)

        contentHostView.onEffectiveAppearanceDidChange = { [weak self] in
            self?.renderPreview(animated: false)
        }

        apply(appearance: appearance)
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
            210
        case .horizontal:
            currentAppearance.preeditMode == .panel ? 124 : 96
        }
        return NSSize(width: NSView.noIntrinsicMetric, height: max(minHeight, contentHeight + 32))
    }

    override func layout() {
        super.layout()
        backdropView.frame = bounds

        contentHostView.layoutSubtreeIfNeeded()
        let fittingSize = contentHostView.fittingSize
        let availableWidth = max(120, bounds.width - 28)
        let availableHeight = max(36, bounds.height - 20)
        let targetSize = NSSize(
            width: min(availableWidth, max(120, ceil(fittingSize.width))),
            height: min(availableHeight, max(36, ceil(fittingSize.height)))
        )

        let origin = NSPoint(
            x: round((bounds.width - targetSize.width) / 2.0),
            y: round((bounds.height - targetSize.height) / 2.0)
        )
        glassContainer.frame = NSRect(origin: origin, size: targetSize)
        glassView.frame = NSRect(origin: .zero, size: targetSize)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateFrameBorder()
        backdropView.needsDisplay = true
        renderPreview(animated: false)
    }

    func apply(appearance: AppearanceConfiguration) {
        let didLayoutModeChange = currentAppearance.layoutMode != appearance.layoutMode
            || currentAppearance.preeditMode != appearance.preeditMode
            || currentAppearance.density != appearance.density
            || currentAppearance.fontSize != appearance.fontSize
        currentAppearance = appearance
        renderPreview(animated: hasRenderedOnce && !didLayoutModeChange)
        hasRenderedOnce = true
        invalidateIntrinsicContentSize()
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    private func renderPreview(animated: Bool) {
        let theme = GlassThemeRenderer.resolve(appearance: currentAppearance)
        let showsPreedit = theme.preeditMode == .panel
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let shouldAnimate = animated && !reduceMotion

        let mode: PanelContentHostView.Mode = theme.layoutMode == .vertical ? .vertical : .horizontal

        glassView.style = theme.glassStyle
        glassView.tintColor = theme.glassTintColor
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

    private func updateFrameBorder() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
        }
    }
}
