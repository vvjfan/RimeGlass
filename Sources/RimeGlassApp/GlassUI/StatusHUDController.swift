import Cocoa
import QuartzCore

private final class StatusHUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
private final class StatusBadgePillView: NSView {
    private let label = NSTextField(labelWithString: "")
    private var pillBackgroundColor: NSColor = LiquidGlassTokens.NSAccent.blue.withAlphaComponent(0.92)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = LiquidGlassTokens.Radius.sm
        layer?.cornerCurve = .continuous

        label.alignment = .center
        label.maximumNumberOfLines = 1
        label.font = .monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
        label.textColor = .white
        label.translatesAutoresizingMaskIntoConstraints = false

        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: LiquidGlassTokens.ControlHeight.xs),
            widthAnchor.constraint(greaterThanOrEqualToConstant: LiquidGlassTokens.ControlHeight.xs),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(badge: String) {
        label.stringValue = badge
        let isNeutralBadge = (badge == "A" || badge == "英" || badge == "半")
        if isNeutralBadge {
            pillBackgroundColor = NSColor.labelColor.withAlphaComponent(0.14)
            label.textColor = .labelColor
        } else if badge == "✓" {
            pillBackgroundColor = NSColor(srgbRed: 0x29 / 255.0, green: 0xB8 / 255.0, blue: 0x6B / 255.0, alpha: 0.94)
            label.textColor = .white
        } else if badge == "!" {
            pillBackgroundColor = LiquidGlassTokens.NSAccent.coral.withAlphaComponent(0.94)
            label.textColor = .white
        } else if badge == "↻" {
            pillBackgroundColor = LiquidGlassTokens.NSAccent.amber.withAlphaComponent(0.94)
            label.textColor = NSColor(srgbRed: 0.12, green: 0.10, blue: 0.06, alpha: 1.0)
        } else {
            pillBackgroundColor = LiquidGlassTokens.NSAccent.blue.withAlphaComponent(0.92)
            label.textColor = .white
        }
        updateBackgroundLayer()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBackgroundLayer()
    }

    private func updateBackgroundLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = pillBackgroundColor.cgColor
        }
    }
}

@MainActor
private final class StatusHUDSurfaceView: NSView {
    private let rimOverlayView = TopLitRimOverlayView(frame: .zero)
    private var cornerRadius: CGFloat = 16

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        addSubview(rimOverlayView)
        NSLayoutConstraint.activate([
            rimOverlayView.topAnchor.constraint(equalTo: topAnchor),
            rimOverlayView.bottomAnchor.constraint(equalTo: bottomAnchor),
            rimOverlayView.leadingAnchor.constraint(equalTo: leadingAnchor),
            rimOverlayView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        updateSurfaceLayer()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func applyCornerRadius(_ radius: CGFloat) {
        cornerRadius = radius
        updateSurfaceLayer()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateSurfaceLayer()
    }

    private func updateSurfaceLayer() {
        guard let layer else { return }
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        layer.masksToBounds = true
        layer.borderWidth = 0
        layer.borderColor = nil

        effectiveAppearance.performAsCurrentDrawingAppearance {
            if reduceTransparency {
                let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                layer.backgroundColor = isDark
                    ? NSColor(srgbRed: 0.08, green: 0.09, blue: 0.11, alpha: 0.98).cgColor
                    : NSColor(srgbRed: 0.96, green: 0.97, blue: 0.98, alpha: 0.98).cgColor
            } else {
                layer.backgroundColor = nil
            }
        }

        rimOverlayView.configure(
            cornerRadius: cornerRadius,
            increaseContrast: increaseContrast
        )
        CATransaction.commit()
    }
}

@MainActor
final class StatusHUDController {
    static let shared = StatusHUDController()

    private static let statusHUDNotificationName = Notification.Name("dev.rimeglass.statusHUD")

    private let panel: StatusHUDPanel
    private let glassContainer: NSGlassEffectContainerView
    private let glassView: NSGlassEffectView
    private let surfaceView: StatusHUDSurfaceView
    private let contentStack = NSStackView()
    private let badgePill = StatusBadgePillView(frame: .zero)
    private let messageLabel = NSTextField(labelWithString: "")

    private var observerToken: (any NSObjectProtocol)?
    private var hideTask: Task<Void, Never>?
    private var presentationGeneration: UInt64 = 0

    private init() {
        let initialFrame = NSRect(x: 0, y: 0, width: 140, height: 32)
        panel = StatusHUDPanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)) + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false

        glassContainer = NSGlassEffectContainerView(frame: initialFrame)
        glassContainer.spacing = LiquidGlassTokens.Glass.groupSpacing

        glassView = NSGlassEffectView(frame: initialFrame)
        glassView.style = .regular
        glassView.cornerRadius = 16
        glassView.tintColor = nil

        surfaceView = StatusHUDSurfaceView(frame: initialFrame)
        surfaceView.autoresizingMask = [.width, .height]

        contentStack.orientation = .horizontal
        contentStack.alignment = .centerY
        contentStack.spacing = 7
        // Strictly concentric with 32pt HUD height (outerRadius 16 - inset 6 = 10pt, matching 20pt badgePill radius 10pt)
        contentStack.edgeInsets = NSEdgeInsets(top: 6, left: 6, bottom: 6, right: 12)
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        messageLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        messageLabel.textColor = .labelColor
        messageLabel.maximumNumberOfLines = 1
        messageLabel.lineBreakMode = .byTruncatingTail

        contentStack.addArrangedSubview(badgePill)
        contentStack.addArrangedSubview(messageLabel)

        surfaceView.addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: surfaceView.topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: surfaceView.bottomAnchor),
            contentStack.leadingAnchor.constraint(equalTo: surfaceView.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: surfaceView.trailingAnchor)
        ])

        glassView.contentView = surfaceView
        glassContainer.contentView = glassView
        panel.contentView = glassContainer

        observerToken = NotificationCenter.default.addObserver(
            forName: Self.statusHUDNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let badge = (notification.userInfo?["badge"] as? String) ?? ""
            let message = (notification.userInfo?["message"] as? String) ?? ""
            let explicitEnabled = (notification.userInfo?["enabled"] as? Bool) ?? true
            let caretRect = (notification.userInfo?["caretRect"] as? NSRect)
                ?? (notification.userInfo?["caretRect"] as? NSValue)?.rectValue

            Task { @MainActor [weak self] in
                guard let self else { return }
                guard !(badge.isEmpty && message.isEmpty) else { return }
                let appDelegate = AppDelegate.shared ?? (NSApp.delegate as? AppDelegate)
                let configEnabled = appDelegate?.frontendConfig.statusHudEnabled ?? true
                self.show(
                    badge: badge,
                    message: message,
                    near: caretRect,
                    enabled: configEnabled && explicitEnabled
                )
            }
        }
    }

    func show(badge: String, message: String, near caretRect: NSRect? = nil, enabled: Bool = true) {
        hideTask?.cancel()
        hideTask = nil
        presentationGeneration &+= 1
        let currentGeneration = presentationGeneration

        guard enabled else {
            panel.orderOut(nil)
            return
        }

        if badge.isEmpty {
            badgePill.isHidden = true
        } else {
            badgePill.isHidden = false
            badgePill.configure(badge: badge)
        }
        messageLabel.isHidden = message.isEmpty
        if !message.isEmpty {
            let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingTail
            var attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraph
            ]
            if let shadow = GlassTextShadowHelper.makeShadow(
                for: surfaceView.effectiveAppearance,
                enabled: !reduceTransparency
            ) {
                attrs[.shadow] = shadow
            }
            messageLabel.attributedStringValue = NSAttributedString(string: message, attributes: attrs)
        } else {
            messageLabel.stringValue = ""
        }

        contentStack.layoutSubtreeIfNeeded()
        let fittingSize = contentStack.fittingSize
        let pillSize = NSSize(
            width: max(56, ceil(fittingSize.width)),
            height: max(32, ceil(fittingSize.height))
        )

        let origin = resolvedOrigin(pillSize: pillSize, near: caretRect)
        let targetFrame = NSRect(origin: origin, size: pillSize)
        let radius = pillSize.height / 2.0
        glassContainer.frame = NSRect(origin: .zero, size: pillSize)
        glassView.frame = NSRect(origin: .zero, size: pillSize)
        glassView.cornerRadius = radius
        surfaceView.frame = NSRect(origin: .zero, size: pillSize)
        surfaceView.applyCornerRadius(radius)
        panel.setFrame(targetFrame, display: true)
        panel.invalidateShadow()

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduceMotion {
            panel.alphaValue = 1.0
            panel.orderFrontRegardless()
        } else {
            let wasVisible = panel.isVisible && panel.alphaValue > 0.25
            if !wasVisible {
                panel.alphaValue = 0.0
                panel.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.14
                    context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    panel.animator().alphaValue = 1.0
                }
            } else {
                panel.alphaValue = 1.0
                panel.orderFrontRegardless()
            }
        }

        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(850))
            guard let self, !Task.isCancelled, self.presentationGeneration == currentGeneration else {
                return
            }
            self.fadeOutIfMatching(generation: currentGeneration)
        }
    }

    private func fadeOutIfMatching(generation: UInt64) {
        guard presentationGeneration == generation else { return }

        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderOut(nil)
            panel.alphaValue = 1.0
            return
        }

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.presentationGeneration == generation else { return }
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1.0
            }
        })
    }

    private func resolvedOrigin(pillSize: NSSize, near caretRect: NSRect?) -> NSPoint {
        let hasValidCaret: Bool = if let rect = caretRect {
            rect != .zero
                && rect.origin.x.isFinite
                && rect.origin.y.isFinite
                && rect.size.width.isFinite
                && rect.size.height.isFinite
        } else {
            false
        }

        let mouse = NSEvent.mouseLocation
        let anchorRect: NSRect
        if hasValidCaret, let rect = caretRect {
            anchorRect = rect
        } else {
            anchorRect = NSRect(x: mouse.x + 10, y: mouse.y + 14, width: 1, height: 1)
        }

        let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchorRect) || $0.frame.contains(anchorRect.origin) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var x = anchorRect.minX
        var y = anchorRect.maxY + 10

        if x + pillSize.width > visibleFrame.maxX - 10 {
            x = visibleFrame.maxX - pillSize.width - 10
        }
        if x < visibleFrame.minX + 10 {
            x = visibleFrame.minX + 10
        }

        if y + pillSize.height > visibleFrame.maxY - 10 {
            let belowY = anchorRect.minY - pillSize.height - 10
            if belowY >= visibleFrame.minY + 10 {
                y = belowY
            } else {
                y = max(visibleFrame.minY + 10, visibleFrame.maxY - pillSize.height - 10)
            }
        }
        if y < visibleFrame.minY + 10 {
            y = visibleFrame.minY + 10
        }

        return NSPoint(x: round(x), y: round(y))
    }
}
