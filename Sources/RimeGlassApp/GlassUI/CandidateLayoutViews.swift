import Cocoa
import QuartzCore
import RimeGlassBridge
import RimeGlassCore

@MainActor
final class GlassAccessoryButton: NSButton {
    var onClick: (() -> Void)?
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isPressedState = false
    private var hoverColor: NSColor = NSColor.labelColor.withAlphaComponent(0.08)

    init(symbolName: String, fallbackTitle: String, accessibilityDescription: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous

        if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: accessibilityDescription) {
            let config = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
            image = symbol.withSymbolConfiguration(config) ?? symbol
            imagePosition = .imageOnly
        } else {
            title = fallbackTitle
            font = .systemFont(ofSize: 12, weight: .medium)
            imagePosition = .noImage
        }

        toolTip = accessibilityDescription
        target = self
        action = #selector(handleClick(_:))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 24, height: 24)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override var acceptsFirstResponder: Bool {
        false
    }

    override func layout() {
        super.layout()
        updateVisualState(animated: false)
    }

    func applyTheme(_ theme: ResolvedGlassTheme) {
        contentTintColor = theme.accessoryTintColor
        hoverColor = theme.hoverFillColor
        updateVisualState(animated: false)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
        updateVisualState(animated: true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
        isPressedState = false
        updateVisualState(animated: true)
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isPressedState = true
        updateVisualState(animated: true)
        super.mouseDown(with: event)
        isPressedState = false
        updateVisualState(animated: true)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateVisualState(animated: false)
    }

    private func updateVisualState(animated: Bool) {
        let shouldShowHover = (isHovered || isPressedState) && isEnabled
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = shouldShowHover ? hoverColor.cgColor : nil
        }

        guard let layer else { return }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let targetScale: CGFloat = if reduceMotion || !isEnabled {
            1.0
        } else if isPressedState {
            LiquidGlassTokens.Motion.iconPressScale
        } else if isHovered {
            LiquidGlassTokens.Motion.iconHoverScale
        } else {
            1.0
        }

        let targetTransform = centeredScaleTransform(scale: targetScale)
        let currentTransform = layer.presentation()?.transform ?? layer.transform
        layer.transform = targetTransform

        guard animated && !reduceMotion && bounds.width > 0 else {
            layer.removeAnimation(forKey: "iconMotion")
            return
        }

        let anim = CABasicAnimation(keyPath: "transform")
        anim.fromValue = NSValue(caTransform3D: currentTransform)
        anim.toValue = NSValue(caTransform3D: targetTransform)
        anim.duration = isPressedState
            ? LiquidGlassTokens.Motion.iconPressDuration
            : LiquidGlassTokens.Motion.iconHoverDuration
        anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(anim, forKey: "iconMotion")
    }

    private func centeredScaleTransform(scale: CGFloat) -> CATransform3D {
        guard abs(scale - 1.0) > 0.0001, bounds.width > 0, bounds.height > 0 else {
            return CATransform3DIdentity
        }
        var transform = CATransform3DIdentity
        transform = CATransform3DTranslate(transform, bounds.midX, bounds.midY, 0)
        transform = CATransform3DScale(transform, scale, scale, 1)
        transform = CATransform3DTranslate(transform, -bounds.midX, -bounds.midY, 0)
        return transform
    }

    @objc private func handleClick(_ sender: Any?) {
        guard isEnabled else { return }
        onClick?()
    }
}

@MainActor
final class SelectionPillHostView: NSView {
    private let flippedFlag: Bool
    private let pillShadowLayer = CALayer()
    private let pillFillLayer = CALayer()
    private let specularLayer = CAGradientLayer()

    private var lastFillColor: NSColor?
    private var lastBorderColor: NSColor?
    private var lastBorderWidth: CGFloat = 0.5
    private var lastShadowColor: NSColor?
    private var lastShadowRadius: CGFloat = 0
    private var lastShadowOffset: CGSize = .zero
    private var lastUsesSpecularSheen: Bool = false

    override var isFlipped: Bool { flippedFlag }

    init(flipped: Bool = false) {
        self.flippedFlag = flipped
        super.init(frame: .zero)
        wantsLayer = true

        pillShadowLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        pillShadowLayer.masksToBounds = false
        pillShadowLayer.isHidden = true

        pillFillLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        pillFillLayer.masksToBounds = true

        specularLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        specularLayer.startPoint = CGPoint(x: 0.5, y: flipped ? 0.0 : 1.0)
        specularLayer.endPoint = CGPoint(x: 0.5, y: flipped ? 1.0 : 0.0)
        specularLayer.locations = [0.0, 0.45, 1.0]

        pillFillLayer.addSublayer(specularLayer)
        pillShadowLayer.addSublayer(pillFillLayer)
        ensurePillLayer()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        ensurePillLayer()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        guard !pillShadowLayer.isHidden, let fill = lastFillColor else { return }
        applyColors(
            fillColor: fill,
            borderColor: lastBorderColor,
            borderWidth: lastBorderWidth,
            shadowColor: lastShadowColor,
            shadowRadius: lastShadowRadius,
            shadowOffset: lastShadowOffset,
            usesSpecularSheen: lastUsesSpecularSheen
        )
    }

    func movePill(
        to targetRect: CGRect,
        cornerRadius: CGFloat,
        fillColor: NSColor,
        borderColor: NSColor?,
        borderWidth: CGFloat = 0.5,
        shadowColor: NSColor? = nil,
        shadowRadius: CGFloat = 0,
        shadowOffset: CGSize = .zero,
        usesSpecularSheen: Bool = false,
        animated: Bool
    ) {
        ensurePillLayer()

        lastFillColor = fillColor
        lastBorderColor = borderColor
        lastBorderWidth = borderWidth
        lastShadowColor = shadowColor
        lastShadowRadius = shadowRadius
        lastShadowOffset = shadowOffset
        lastUsesSpecularSheen = usesSpecularSheen

        guard !targetRect.isEmpty, targetRect.width > 0, targetRect.height > 0 else {
            hidePill()
            return
        }

        let wasHidden = pillShadowLayer.isHidden
        let hasPreviousGeometry = !wasHidden && pillShadowLayer.bounds.width > 0 && pillShadowLayer.bounds.height > 0
        let fromPosition = pillShadowLayer.presentation()?.position ?? pillShadowLayer.position
        let fromBounds = pillShadowLayer.presentation()?.bounds ?? pillShadowLayer.bounds
        let fromChildBounds = pillFillLayer.presentation()?.bounds ?? pillFillLayer.bounds

        let targetPosition = CGPoint(x: targetRect.midX, y: targetRect.midY)
        let targetBounds = CGRect(origin: .zero, size: targetRect.size)
        let childCenter = CGPoint(x: targetBounds.width / 2.0, y: targetBounds.height / 2.0)
        let fromChildCenter = CGPoint(x: fromChildBounds.width / 2.0, y: fromChildBounds.height / 2.0)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pillShadowLayer.isHidden = false
        pillShadowLayer.cornerRadius = cornerRadius
        pillShadowLayer.cornerCurve = .continuous

        pillFillLayer.cornerRadius = cornerRadius
        pillFillLayer.cornerCurve = .continuous
        pillFillLayer.position = childCenter
        pillFillLayer.bounds = targetBounds

        specularLayer.isHidden = !usesSpecularSheen
        specularLayer.position = childCenter
        specularLayer.bounds = targetBounds

        applyColors(
            fillColor: fillColor,
            borderColor: borderColor,
            borderWidth: borderWidth,
            shadowColor: shadowColor,
            shadowRadius: shadowRadius,
            shadowOffset: shadowOffset,
            usesSpecularSheen: usesSpecularSheen
        )

        pillShadowLayer.position = targetPosition
        pillShadowLayer.bounds = targetBounds
        CATransaction.commit()

        guard animated, hasPreviousGeometry else {
            pillShadowLayer.removeAllAnimations()
            pillFillLayer.removeAllAnimations()
            specularLayer.removeAllAnimations()
            return
        }

        let posAnim = CASpringAnimation(keyPath: "position")
        posAnim.fromValue = fromPosition
        posAnim.toValue = targetPosition
        posAnim.mass = 1.0
        posAnim.stiffness = 480
        posAnim.damping = 36
        posAnim.duration = posAnim.settlingDuration

        let boundsAnim = CASpringAnimation(keyPath: "bounds")
        boundsAnim.fromValue = fromBounds
        boundsAnim.toValue = targetBounds
        boundsAnim.mass = 1.0
        boundsAnim.stiffness = 480
        boundsAnim.damping = 36
        boundsAnim.duration = boundsAnim.settlingDuration

        let childPosAnim = CASpringAnimation(keyPath: "position")
        childPosAnim.fromValue = fromChildCenter
        childPosAnim.toValue = childCenter
        childPosAnim.mass = 1.0
        childPosAnim.stiffness = 480
        childPosAnim.damping = 36
        childPosAnim.duration = childPosAnim.settlingDuration

        pillShadowLayer.add(posAnim, forKey: "pillPosition")
        pillShadowLayer.add(boundsAnim, forKey: "pillBounds")
        pillFillLayer.add(childPosAnim, forKey: "pillChildPosition")
        pillFillLayer.add(boundsAnim, forKey: "pillChildBounds")
        specularLayer.add(childPosAnim, forKey: "specularPosition")
        specularLayer.add(boundsAnim, forKey: "specularBounds")
    }

    func hidePill() {
        pillShadowLayer.removeAllAnimations()
        pillFillLayer.removeAllAnimations()
        specularLayer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pillShadowLayer.isHidden = true
        CATransaction.commit()
    }

    private func applyColors(
        fillColor: NSColor,
        borderColor: NSColor?,
        borderWidth: CGFloat,
        shadowColor: NSColor?,
        shadowRadius: CGFloat,
        shadowOffset: CGSize,
        usesSpecularSheen: Bool
    ) {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            pillShadowLayer.backgroundColor = fillColor.cgColor
            if let borderColor {
                pillShadowLayer.borderColor = borderColor.cgColor
                pillShadowLayer.borderWidth = borderWidth
            } else {
                pillShadowLayer.borderColor = nil
                pillShadowLayer.borderWidth = 0
            }
            if let shadowColor, shadowRadius > 0 {
                pillShadowLayer.shadowColor = shadowColor.cgColor
                pillShadowLayer.shadowOpacity = 1.0
                pillShadowLayer.shadowRadius = shadowRadius
                pillShadowLayer.shadowOffset = shadowOffset
            } else {
                pillShadowLayer.shadowOpacity = 0
                pillShadowLayer.shadowRadius = 0
            }
            if usesSpecularSheen {
                let topAlpha: CGFloat = isDark ? 0.18 : 0.62
                let midAlpha: CGFloat = isDark ? 0.04 : 0.14
                specularLayer.colors = [
                    NSColor.white.withAlphaComponent(topAlpha).cgColor,
                    NSColor.white.withAlphaComponent(midAlpha).cgColor,
                    NSColor.white.withAlphaComponent(0.0).cgColor
                ]
            }
        }
    }

    private func ensurePillLayer() {
        if !wantsLayer {
            wantsLayer = true
        }
        if pillShadowLayer.superlayer !== layer {
            layer?.addSublayer(pillShadowLayer)
        }
    }
}

@MainActor
final class PreeditHeaderView: NSView {
    private let rowStack = NSStackView()
    private let textField = NSTextField(labelWithString: "")
    private let collapseButton = GlassAccessoryButton(
        symbolName: "chevron.up",
        fallbackTitle: "▴",
        accessibilityDescription: "收起候选网格"
    )
    private let separatorView = NSView()
    private var leadingConstraint: NSLayoutConstraint!
    private var trailingConstraint: NSLayoutConstraint!
    private var topConstraint: NSLayoutConstraint!
    private var currentSeparatorColor: NSColor = .separatorColor
    private var lastPreedit: String = ""
    private var lastCaretPosition: Int = 0
    private var lastTheme: ResolvedGlassTheme?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        rowStack.orientation = .horizontal
        rowStack.alignment = .centerY
        rowStack.spacing = 8
        rowStack.translatesAutoresizingMaskIntoConstraints = false

        textField.lineBreakMode = .byTruncatingHead
        textField.maximumNumberOfLines = 1
        textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textField.setContentHuggingPriority(.defaultLow, for: .horizontal)

        collapseButton.isHidden = true
        collapseButton.setContentHuggingPriority(.required, for: .horizontal)
        collapseButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        rowStack.addArrangedSubview(textField)
        rowStack.addArrangedSubview(collapseButton)

        separatorView.wantsLayer = true
        separatorView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(rowStack)
        addSubview(separatorView)

        topConstraint = rowStack.topAnchor.constraint(equalTo: topAnchor, constant: 6)
        leadingConstraint = rowStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12)
        trailingConstraint = rowStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12)

        NSLayoutConstraint.activate([
            topConstraint,
            leadingConstraint,
            trailingConstraint,
            separatorView.topAnchor.constraint(equalTo: rowStack.bottomAnchor, constant: 5),
            separatorView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            separatorView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            separatorView.heightAnchor.constraint(equalToConstant: 0.5),
            separatorView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        preedit: String,
        caretPosition: Int,
        theme: ResolvedGlassTheme,
        showsCollapseButton: Bool,
        onCollapse: (() -> Void)?
    ) {
        lastPreedit = preedit
        lastCaretPosition = caretPosition
        lastTheme = theme

        topConstraint.constant = theme.panelInsets.top
        leadingConstraint.constant = theme.panelInsets.left + 2
        trailingConstraint.constant = -(theme.panelInsets.right + 2)

        textField.attributedStringValue = buildAttributedPreedit(
            preedit: preedit,
            caretPosition: caretPosition,
            theme: theme
        )

        collapseButton.isHidden = !showsCollapseButton
        collapseButton.applyTheme(theme)
        collapseButton.onClick = onCollapse

        currentSeparatorColor = theme.separatorColor
        applySeparatorColor()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applySeparatorColor()
        if let lastTheme {
            textField.attributedStringValue = buildAttributedPreedit(
                preedit: lastPreedit,
                caretPosition: lastCaretPosition,
                theme: lastTheme
            )
        }
    }

    private func applySeparatorColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            separatorView.layer?.backgroundColor = currentSeparatorColor.cgColor
        }
    }

    private func buildAttributedPreedit(
        preedit: String,
        caretPosition: Int,
        theme: ResolvedGlassTheme
    ) -> NSAttributedString {
        let utf8 = preedit.utf8
        let clampedBytes = max(0, min(caretPosition, utf8.count))
        let utf8Index = utf8.index(utf8.startIndex, offsetBy: clampedBytes)
        let splitIndex = utf8Index.samePosition(in: preedit)
            ?? utf8Index.samePosition(in: preedit.unicodeScalars)
            ?? preedit.endIndex

        let prefix = String(preedit[..<splitIndex])
        let suffix = String(preedit[splitIndex...])
        let glassShadow = GlassTextShadowHelper.makeShadow(
            for: effectiveAppearance,
            enabled: theme.usesGlassTextShadow
        )

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingHead

        func makeAttributes(color: NSColor) -> [NSAttributedString.Key: Any] {
            var attrs: [NSAttributedString.Key: Any] = [
                .font: theme.preeditFont,
                .foregroundColor: color,
                .paragraphStyle: paragraph
            ]
            if let glassShadow {
                attrs[.shadow] = glassShadow
            }
            return attrs
        }

        let result = NSMutableAttributedString()
        if !prefix.isEmpty {
            result.append(NSAttributedString(string: prefix, attributes: makeAttributes(color: theme.preeditTextColor)))
        }

        if !suffix.isEmpty {
            result.append(NSAttributedString(string: "▏", attributes: makeAttributes(color: theme.preeditHighlightedColor)))
            result.append(NSAttributedString(string: suffix, attributes: makeAttributes(color: theme.preeditTextColor.withAlphaComponent(0.72))))
        } else if !prefix.isEmpty {
            result.append(NSAttributedString(string: "▏", attributes: makeAttributes(color: theme.preeditHighlightedColor.withAlphaComponent(0.72))))
        }

        return result
    }
}

@MainActor
final class CandidateItemView: NSView {
    enum ItemStyle {
        case horizontal
        case vertical
        case grid
    }

    let candidate: RimeCandidateItem
    var onSelect: ((Int) -> Void)?
    var onDelete: ((Int) -> Void)?

    private let displayNumber: Int
    private let style: ItemStyle
    private let contentStack = NSStackView()
    private let numberLabel = NSTextField(labelWithString: "")
    private let wordLabel = NSTextField(labelWithString: "")
    private let commentLabel = NSTextField(labelWithString: "")
    private let spacerView = NSView()

    private let hoverLayer = CALayer()
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isHighlighted = false
    private var mouseDownInside = false
    private var currentTheme: ResolvedGlassTheme?

    init(
        displayNumber: Int,
        candidate: RimeCandidateItem,
        style: ItemStyle,
        isHighlighted: Bool,
        theme: ResolvedGlassTheme
    ) {
        self.displayNumber = displayNumber
        self.candidate = candidate
        self.style = style
        self.isHighlighted = isHighlighted
        self.currentTheme = theme
        super.init(frame: .zero)

        wantsLayer = true
        layer?.cornerRadius = theme.selectionCornerRadius
        layer?.cornerCurve = .continuous

        hoverLayer.cornerRadius = theme.selectionCornerRadius
        hoverLayer.cornerCurve = .continuous
        hoverLayer.isHidden = true
        layer?.addSublayer(hoverLayer)

        contentStack.orientation = .horizontal
        contentStack.alignment = .firstBaseline
        contentStack.spacing = style == .grid ? 4 : 5
        contentStack.edgeInsets = theme.itemPadding
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        numberLabel.maximumNumberOfLines = 1
        numberLabel.lineBreakMode = .byClipping

        wordLabel.maximumNumberOfLines = 1

        let hasComment = !(candidate.comment ?? "").isEmpty
        commentLabel.isHidden = !hasComment
        commentLabel.maximumNumberOfLines = 1

        switch style {
        case .horizontal:
            translatesAutoresizingMaskIntoConstraints = false
            numberLabel.setContentHuggingPriority(.required, for: .horizontal)
            numberLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            wordLabel.lineBreakMode = .byTruncatingTail
            wordLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
            wordLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            commentLabel.lineBreakMode = .byTruncatingTail
            commentLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

            contentStack.addArrangedSubview(numberLabel)
            contentStack.addArrangedSubview(wordLabel)
            if hasComment {
                contentStack.addArrangedSubview(commentLabel)
            }

        case .vertical:
            translatesAutoresizingMaskIntoConstraints = false
            numberLabel.alignment = .right
            numberLabel.setContentHuggingPriority(.required, for: .horizontal)
            numberLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

            wordLabel.lineBreakMode = .byTruncatingTail
            wordLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
            wordLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

            spacerView.translatesAutoresizingMaskIntoConstraints = false
            spacerView.setContentHuggingPriority(.init(1), for: .horizontal)
            spacerView.setContentCompressionResistancePriority(.init(1), for: .horizontal)

            commentLabel.alignment = .right
            commentLabel.lineBreakMode = .byTruncatingTail
            commentLabel.setContentHuggingPriority(.required, for: .horizontal)
            commentLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

            contentStack.addArrangedSubview(numberLabel)
            contentStack.addArrangedSubview(wordLabel)
            contentStack.addArrangedSubview(spacerView)
            if hasComment {
                contentStack.addArrangedSubview(commentLabel)
            }

            NSLayoutConstraint.activate([
                numberLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 18)
            ])

        case .grid:
            translatesAutoresizingMaskIntoConstraints = true
            numberLabel.alignment = .right
            numberLabel.setContentHuggingPriority(.required, for: .horizontal)
            numberLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

            wordLabel.lineBreakMode = .byTruncatingTail
            wordLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
            wordLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

            commentLabel.lineBreakMode = .byTruncatingTail
            commentLabel.setContentHuggingPriority(.required, for: .horizontal)
            commentLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            contentStack.addArrangedSubview(numberLabel)
            contentStack.addArrangedSubview(wordLabel)
            if hasComment {
                contentStack.addArrangedSubview(commentLabel)
            }

            NSLayoutConstraint.activate([
                numberLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 14)
            ])
        }

        addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: bottomAnchor),
            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])

        setHighlighted(isHighlighted, theme: theme)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hoverLayer.frame = bounds
        CATransaction.commit()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
        updateHoverLayer()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
        updateHoverLayer()
    }

    override func mouseDown(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        mouseDownInside = bounds.contains(localPoint)
    }

    override func mouseUp(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        let shouldTrigger = mouseDownInside && bounds.contains(localPoint)
        mouseDownInside = false
        if shouldTrigger {
            onSelect?(candidate.index)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let contextMenu = NSMenu(title: "CandidateActions")

        let deleteItem = NSMenuItem(
            title: "删除此用户词",
            action: #selector(handleDeleteAction(_:)),
            keyEquivalent: ""
        )
        deleteItem.target = self
        deleteItem.image = NSImage(systemSymbolName: "trash", accessibilityDescription: "删除此用户词")
        contextMenu.addItem(deleteItem)

        let copyItem = NSMenuItem(
            title: "复制候选词",
            action: #selector(handleCopyAction(_:)),
            keyEquivalent: ""
        )
        copyItem.target = self
        copyItem.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "复制候选词")
        contextMenu.addItem(copyItem)

        return contextMenu
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyLabelStyling()
        updateHoverLayer()
    }

    func setHighlighted(_ highlighted: Bool, theme: ResolvedGlassTheme) {
        isHighlighted = highlighted
        currentTheme = theme
        hoverLayer.cornerRadius = theme.selectionCornerRadius
        applyLabelStyling()
        updateHoverLayer()
    }

    private func applyLabelStyling() {
        guard let theme = currentTheme else { return }

        let shadowEnabled = isHighlighted
            ? theme.highlightedUsesGlassTextShadow
            : theme.usesGlassTextShadow
        let textShadow = GlassTextShadowHelper.makeShadow(
            for: effectiveAppearance,
            enabled: shadowEnabled
        )

        numberLabel.attributedStringValue = makeStyledText(
            "\(displayNumber)",
            font: theme.labelFont,
            color: isHighlighted ? theme.highlightedLabelTextColor : theme.labelTextColor,
            alignment: style == .horizontal ? .natural : .right,
            lineBreakMode: .byClipping,
            shadow: textShadow
        )

        wordLabel.attributedStringValue = makeStyledText(
            candidate.text,
            font: isHighlighted ? theme.highlightedCandidateFont : theme.candidateFont,
            color: isHighlighted ? theme.highlightedCandidateTextColor : theme.candidateTextColor,
            alignment: .natural,
            lineBreakMode: .byTruncatingTail,
            shadow: textShadow
        )

        if let comment = candidate.comment, !comment.isEmpty {
            commentLabel.attributedStringValue = makeStyledText(
                comment,
                font: theme.commentFont,
                color: isHighlighted ? theme.highlightedCommentTextColor : theme.commentTextColor,
                alignment: style == .vertical ? .right : .natural,
                lineBreakMode: .byTruncatingTail,
                shadow: textShadow
            )
        } else {
            commentLabel.stringValue = ""
        }
    }

    private func makeStyledText(
        _ string: String,
        font: NSFont,
        color: NSColor,
        alignment: NSTextAlignment,
        lineBreakMode: NSLineBreakMode,
        shadow: NSShadow?
    ) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = lineBreakMode
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        if let shadow {
            attrs[.shadow] = shadow
        }
        return NSAttributedString(string: string, attributes: attrs)
    }

    private func updateHoverLayer() {
        guard let theme = currentTheme else { return }
        let shouldShow = isHovered && !isHighlighted
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hoverLayer.isHidden = !shouldShow
        if shouldShow {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                hoverLayer.backgroundColor = theme.hoverFillColor.cgColor
            }
        }
        CATransaction.commit()
    }

    @objc private func handleDeleteAction(_ sender: Any?) {
        onDelete?(candidate.index)
    }

    @objc private func handleCopyAction(_ sender: Any?) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        _ = pasteboard.setString(candidate.text, forType: .string)
    }
}

@MainActor
final class HorizontalCandidateBarView: NSView {
    private let pillHostView = SelectionPillHostView(flipped: false)
    private let barStack = NSStackView()
    private let accessoryStack = NSStackView()
    private let accessoryDivider = NSView()
    private let prevButton = GlassAccessoryButton(symbolName: "chevron.left", fallbackTitle: "‹", accessibilityDescription: "上一页")
    private let nextButton = GlassAccessoryButton(symbolName: "chevron.right", fallbackTitle: "›", accessibilityDescription: "下一页")
    private let expandButton = GlassAccessoryButton(symbolName: "chevron.down", fallbackTitle: "▾", accessibilityDescription: "展开多行候选")

    private var itemViews: [CandidateItemView] = []
    private var highlightedIndexOnPage: Int = -1
    private var currentTheme: ResolvedGlassTheme?
    private var pendingAnimatedPillSync: Bool = false

    private var topConstraint: NSLayoutConstraint!
    private var bottomConstraint: NSLayoutConstraint!
    private var leadingConstraint: NSLayoutConstraint!
    private var trailingConstraint: NSLayoutConstraint!

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        pillHostView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(pillHostView)

        barStack.orientation = .horizontal
        barStack.alignment = .centerY
        barStack.spacing = 6
        barStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(barStack)

        accessoryDivider.wantsLayer = true
        accessoryDivider.translatesAutoresizingMaskIntoConstraints = false
        accessoryDivider.layer?.cornerRadius = 0.25

        accessoryStack.orientation = .horizontal
        accessoryStack.alignment = .centerY
        accessoryStack.spacing = 2
        accessoryStack.translatesAutoresizingMaskIntoConstraints = false
        accessoryStack.addArrangedSubview(accessoryDivider)
        accessoryStack.setCustomSpacing(6, after: accessoryDivider)
        accessoryStack.addArrangedSubview(prevButton)
        accessoryStack.addArrangedSubview(nextButton)
        accessoryStack.addArrangedSubview(expandButton)

        topConstraint = barStack.topAnchor.constraint(equalTo: topAnchor, constant: 6)
        bottomConstraint = barStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        leadingConstraint = barStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10)
        trailingConstraint = barStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10)

        NSLayoutConstraint.activate([
            pillHostView.topAnchor.constraint(equalTo: topAnchor),
            pillHostView.bottomAnchor.constraint(equalTo: bottomAnchor),
            pillHostView.leadingAnchor.constraint(equalTo: leadingAnchor),
            pillHostView.trailingAnchor.constraint(equalTo: trailingAnchor),
            accessoryDivider.widthAnchor.constraint(equalToConstant: 0.5),
            accessoryDivider.heightAnchor.constraint(equalToConstant: 14),
            topConstraint,
            bottomConstraint,
            leadingConstraint,
            trailingConstraint
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let animated = pendingAnimatedPillSync
        pendingAnimatedPillSync = false
        syncSelectionPill(animated: animated)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyDividerColor()
    }

    func configure(
        candidates: [RimeCandidateItem],
        highlightedIndexOnPage: Int,
        pageIndex: Int,
        isLastPage: Bool,
        canExpand: Bool,
        hasPreeditHeader: Bool,
        theme: ResolvedGlassTheme,
        animated: Bool,
        onSelect: @escaping (Int) -> Void,
        onDelete: @escaping (Int) -> Void,
        onChangePage: @escaping (Bool) -> Void,
        onExpand: @escaping () -> Void
    ) {
        self.highlightedIndexOnPage = highlightedIndexOnPage
        self.currentTheme = theme
        self.pendingAnimatedPillSync = animated

        topConstraint.constant = hasPreeditHeader ? max(4, theme.panelInsets.top - 1) : theme.panelInsets.top
        bottomConstraint.constant = -theme.panelInsets.bottom
        leadingConstraint.constant = theme.panelInsets.left
        trailingConstraint.constant = -theme.panelInsets.right
        barStack.spacing = theme.itemSpacing

        barStack.arrangedSubviews.forEach {
            barStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        itemViews.removeAll()

        for (offset, candidate) in candidates.enumerated() {
            let isHighlighted = offset == highlightedIndexOnPage
            let itemView = CandidateItemView(
                displayNumber: offset + 1,
                candidate: candidate,
                style: .horizontal,
                isHighlighted: isHighlighted,
                theme: theme
            )
            itemView.onSelect = onSelect
            itemView.onDelete = onDelete
            itemViews.append(itemView)
            barStack.addArrangedSubview(itemView)
        }

        let showPaging = pageIndex > 0 || !isLastPage
        let showAccessory = showPaging || canExpand
        accessoryDivider.isHidden = !showAccessory
        prevButton.isHidden = !showPaging
        nextButton.isHidden = !showPaging
        prevButton.isEnabled = pageIndex > 0
        nextButton.isEnabled = !isLastPage
        expandButton.isHidden = !canExpand

        prevButton.applyTheme(theme)
        nextButton.applyTheme(theme)
        expandButton.applyTheme(theme)
        applyDividerColor()

        prevButton.onClick = { onChangePage(true) }
        nextButton.onClick = { onChangePage(false) }
        expandButton.onClick = onExpand

        if showAccessory {
            barStack.addArrangedSubview(accessoryStack)
        }

        needsLayout = true
    }

    func resetPill() {
        pendingAnimatedPillSync = false
        highlightedIndexOnPage = -1
        pillHostView.hidePill()
    }

    private func syncSelectionPill(animated: Bool) {
        guard let theme = currentTheme,
              bounds.width > 0,
              bounds.height > 0,
              highlightedIndexOnPage >= 0,
              highlightedIndexOnPage < itemViews.count else {
            pillHostView.hidePill()
            return
        }

        let activeView = itemViews[highlightedIndexOnPage]
        guard activeView.bounds.width > 0, activeView.bounds.height > 0 else {
            return
        }

        let targetRect = pillHostView.convert(activeView.bounds, from: activeView)
        guard targetRect.width > 0, targetRect.height > 0 else {
            return
        }

        let concentricRadius = min(theme.selectionCornerRadius, targetRect.height / 2.0)
        pillHostView.movePill(
            to: targetRect,
            cornerRadius: concentricRadius,
            fillColor: theme.selectionFillColor,
            borderColor: theme.selectionBorderColor,
            borderWidth: theme.selectionBorderWidth,
            shadowColor: theme.selectionShadowColor,
            shadowRadius: theme.selectionShadowRadius,
            shadowOffset: theme.selectionShadowOffset,
            usesSpecularSheen: theme.selectionUsesSpecularSheen,
            animated: animated
        )
    }

    private func applyDividerColor() {
        let color = (currentTheme?.separatorColor ?? .separatorColor).withAlphaComponent(0.75)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            accessoryDivider.layer?.backgroundColor = color.cgColor
        }
    }
}

@MainActor
final class VerticalCandidateListView: NSView {
    private let pillHostView = SelectionPillHostView(flipped: false)
    private let mainStack = NSStackView()
    private let rowsStack = NSStackView()
    private let footerStack = NSStackView()
    private let pageLabel = NSTextField(labelWithString: "")
    private let prevButton = GlassAccessoryButton(symbolName: "chevron.left", fallbackTitle: "‹", accessibilityDescription: "上一页")
    private let nextButton = GlassAccessoryButton(symbolName: "chevron.right", fallbackTitle: "›", accessibilityDescription: "下一页")
    private let expandButton = GlassAccessoryButton(symbolName: "chevron.down", fallbackTitle: "▾", accessibilityDescription: "展开多行候选")

    private var itemViews: [CandidateItemView] = []
    private var highlightedIndexOnPage: Int = -1
    private var currentTheme: ResolvedGlassTheme?
    private var pendingAnimatedPillSync: Bool = false

    private var topConstraint: NSLayoutConstraint!
    private var bottomConstraint: NSLayoutConstraint!
    private var leadingConstraint: NSLayoutConstraint!
    private var trailingConstraint: NSLayoutConstraint!

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        pillHostView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(pillHostView)

        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 6
        mainStack.translatesAutoresizingMaskIntoConstraints = false

        rowsStack.orientation = .vertical
        rowsStack.alignment = .leading
        rowsStack.spacing = 4
        rowsStack.translatesAutoresizingMaskIntoConstraints = false

        footerStack.orientation = .horizontal
        footerStack.alignment = .centerY
        footerStack.spacing = 6
        footerStack.translatesAutoresizingMaskIntoConstraints = false

        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)

        pageLabel.maximumNumberOfLines = 1
        footerStack.addArrangedSubview(pageLabel)
        footerStack.addArrangedSubview(spacer)
        footerStack.addArrangedSubview(prevButton)
        footerStack.addArrangedSubview(nextButton)
        footerStack.addArrangedSubview(expandButton)

        mainStack.addArrangedSubview(rowsStack)
        mainStack.addArrangedSubview(footerStack)
        addSubview(mainStack)

        topConstraint = mainStack.topAnchor.constraint(equalTo: topAnchor, constant: 6)
        bottomConstraint = mainStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        leadingConstraint = mainStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10)
        trailingConstraint = mainStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10)

        NSLayoutConstraint.activate([
            pillHostView.topAnchor.constraint(equalTo: topAnchor),
            pillHostView.bottomAnchor.constraint(equalTo: bottomAnchor),
            pillHostView.leadingAnchor.constraint(equalTo: leadingAnchor),
            pillHostView.trailingAnchor.constraint(equalTo: trailingAnchor),
            topConstraint,
            bottomConstraint,
            leadingConstraint,
            trailingConstraint,
            rowsStack.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            footerStack.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 210)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let animated = pendingAnimatedPillSync
        pendingAnimatedPillSync = false
        syncSelectionPill(animated: animated)
    }

    func configure(
        candidates: [RimeCandidateItem],
        highlightedIndexOnPage: Int,
        pageIndex: Int,
        isLastPage: Bool,
        canExpand: Bool,
        hasPreeditHeader: Bool,
        theme: ResolvedGlassTheme,
        animated: Bool,
        onSelect: @escaping (Int) -> Void,
        onDelete: @escaping (Int) -> Void,
        onChangePage: @escaping (Bool) -> Void,
        onExpand: @escaping () -> Void
    ) {
        self.highlightedIndexOnPage = highlightedIndexOnPage
        self.currentTheme = theme
        self.pendingAnimatedPillSync = animated

        topConstraint.constant = hasPreeditHeader ? max(4, theme.panelInsets.top - 1) : theme.panelInsets.top
        bottomConstraint.constant = -theme.panelInsets.bottom
        leadingConstraint.constant = theme.panelInsets.left
        trailingConstraint.constant = -theme.panelInsets.right
        rowsStack.spacing = theme.rowSpacing
        mainStack.spacing = max(4, theme.rowSpacing + 2)

        rowsStack.arrangedSubviews.forEach {
            rowsStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        itemViews.removeAll()

        for (offset, candidate) in candidates.enumerated() {
            let isHighlighted = offset == highlightedIndexOnPage
            let itemView = CandidateItemView(
                displayNumber: offset + 1,
                candidate: candidate,
                style: .vertical,
                isHighlighted: isHighlighted,
                theme: theme
            )
            itemView.onSelect = onSelect
            itemView.onDelete = onDelete
            itemViews.append(itemView)
            rowsStack.addArrangedSubview(itemView)
            itemView.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
        }

        let showPaging = pageIndex > 0 || !isLastPage
        footerStack.isHidden = !(showPaging || canExpand)
        prevButton.isHidden = !showPaging
        nextButton.isHidden = !showPaging
        prevButton.isEnabled = pageIndex > 0
        nextButton.isEnabled = !isLastPage
        expandButton.isHidden = !canExpand

        pageLabel.font = theme.labelFont
        pageLabel.textColor = theme.labelTextColor
        pageLabel.stringValue = "第 \(pageIndex + 1) 页"
        pageLabel.isHidden = !showPaging

        prevButton.applyTheme(theme)
        nextButton.applyTheme(theme)
        expandButton.applyTheme(theme)

        prevButton.onClick = { onChangePage(true) }
        nextButton.onClick = { onChangePage(false) }
        expandButton.onClick = onExpand

        needsLayout = true
    }

    func resetPill() {
        pendingAnimatedPillSync = false
        highlightedIndexOnPage = -1
        pillHostView.hidePill()
    }

    private func syncSelectionPill(animated: Bool) {
        guard let theme = currentTheme,
              bounds.width > 0,
              bounds.height > 0,
              highlightedIndexOnPage >= 0,
              highlightedIndexOnPage < itemViews.count else {
            pillHostView.hidePill()
            return
        }

        let activeView = itemViews[highlightedIndexOnPage]
        guard activeView.bounds.width > 0, activeView.bounds.height > 0 else {
            return
        }

        let targetRect = pillHostView.convert(activeView.bounds, from: activeView)
        guard targetRect.width > 0, targetRect.height > 0 else {
            return
        }

        let concentricRadius = min(theme.selectionCornerRadius, targetRect.height / 2.0)
        pillHostView.movePill(
            to: targetRect,
            cornerRadius: concentricRadius,
            fillColor: theme.selectionFillColor,
            borderColor: theme.selectionBorderColor,
            borderWidth: theme.selectionBorderWidth,
            shadowColor: theme.selectionShadowColor,
            shadowRadius: theme.selectionShadowRadius,
            shadowOffset: theme.selectionShadowOffset,
            usesSpecularSheen: theme.selectionUsesSpecularSheen,
            animated: animated
        )
    }
}

@MainActor
final class FlippedGridDocumentView: NSView {
    override var isFlipped: Bool { true }

    let pillHostView = SelectionPillHostView(flipped: true)
    private(set) var cellViews: [CandidateItemView] = []
    private var cellFrames: [CGRect] = []
    private var columns = 5

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        addSubview(pillHostView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        pillHostView.frame = bounds
        for (index, view) in cellViews.enumerated() where index < cellFrames.count {
            view.frame = cellFrames[index]
        }
    }

    func rebuildCells(
        candidates: [RimeCandidateItem],
        highlightedOffset: Int,
        columns: Int,
        theme: ResolvedGlassTheme,
        onSelect: @escaping (Int) -> Void,
        onDelete: @escaping (Int) -> Void
    ) -> (contentSize: NSSize, rowHeight: CGFloat, rowSpacing: CGFloat) {
        self.columns = max(1, columns)

        cellViews.forEach { $0.removeFromSuperview() }
        cellViews.removeAll()
        cellFrames.removeAll()

        let insets = theme.panelInsets
        let colSpacing = max(4, theme.itemSpacing)
        let rowSpacing = max(4, theme.rowSpacing)
        let fontSize = theme.candidateFont.pointSize
        let cellWidth = max(88, ceil(fontSize * 5.6) + theme.itemPadding.left + theme.itemPadding.right)
        let rowHeight = ceil(fontSize * 1.45) + theme.itemPadding.top + theme.itemPadding.bottom

        let rowCount = max(1, Int(ceil(Double(candidates.count) / Double(self.columns))))
        let totalWidth = insets.left + insets.right + CGFloat(self.columns) * cellWidth + CGFloat(self.columns - 1) * colSpacing
        let totalHeight = insets.top + insets.bottom + CGFloat(rowCount) * rowHeight + CGFloat(max(0, rowCount - 1)) * rowSpacing

        frame = NSRect(origin: .zero, size: NSSize(width: totalWidth, height: totalHeight))
        pillHostView.frame = bounds

        for (offset, candidate) in candidates.enumerated() {
            let row = offset / self.columns
            let col = offset % self.columns
            let x = insets.left + CGFloat(col) * (cellWidth + colSpacing)
            let y = insets.top + CGFloat(row) * (rowHeight + rowSpacing)
            let cellRect = CGRect(x: x, y: y, width: cellWidth, height: rowHeight)

            let itemView = CandidateItemView(
                displayNumber: candidate.index + 1,
                candidate: candidate,
                style: .grid,
                isHighlighted: offset == highlightedOffset,
                theme: theme
            )
            itemView.onSelect = onSelect
            itemView.onDelete = onDelete
            itemView.frame = cellRect
            addSubview(itemView)
            cellViews.append(itemView)
            cellFrames.append(cellRect)
        }

        return (NSSize(width: totalWidth, height: totalHeight), rowHeight, rowSpacing)
    }

    func updateHighlight(
        toOffset offset: Int,
        theme: ResolvedGlassTheme,
        animated: Bool,
        scrollIntoView: Bool
    ) {
        for (idx, view) in cellViews.enumerated() {
            view.setHighlighted(idx == offset, theme: theme)
        }

        guard offset >= 0 && offset < cellFrames.count else {
            pillHostView.hidePill()
            return
        }

        let targetRect = cellFrames[offset]
        pillHostView.movePill(
            to: targetRect,
            cornerRadius: min(theme.selectionCornerRadius, targetRect.height / 2.0),
            fillColor: theme.selectionFillColor,
            borderColor: theme.selectionBorderColor,
            borderWidth: theme.selectionBorderWidth,
            shadowColor: theme.selectionShadowColor,
            shadowRadius: theme.selectionShadowRadius,
            shadowOffset: theme.selectionShadowOffset,
            usesSpecularSheen: theme.selectionUsesSpecularSheen,
            animated: animated
        )

        if scrollIntoView {
            _ = scrollToVisible(targetRect.insetBy(dx: 0, dy: -6))
        }
    }

    func resetPill() {
        pillHostView.hidePill()
    }
}

@MainActor
final class ExpandableCandidateGridView: NSView {
    private let topBar = NSView()
    private let summaryLabel = NSTextField(labelWithString: "")
    private let collapseButton = GlassAccessoryButton(
        symbolName: "chevron.up",
        fallbackTitle: "▴",
        accessibilityDescription: "收起候选网格"
    )
    private let topSeparator = NSView()
    private let scrollView = NSScrollView()
    private let documentView = FlippedGridDocumentView(frame: .zero)

    private var topBarHeightConstraint: NSLayoutConstraint!
    private var scrollWidthConstraint: NSLayoutConstraint!
    private var scrollHeightConstraint: NSLayoutConstraint!
    private var onNeedMoreCandidates: (() -> Void)?
    private var currentSeparatorColor: NSColor = .separatorColor
    private var isReloadingScroll = false

    static let columns = 5
    private static let maxVisibleRows = 5

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        topBar.translatesAutoresizingMaskIntoConstraints = false
        topBar.clipsToBounds = true
        summaryLabel.maximumNumberOfLines = 1
        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        collapseButton.translatesAutoresizingMaskIntoConstraints = false
        topSeparator.wantsLayer = true
        topSeparator.translatesAutoresizingMaskIntoConstraints = false

        topBar.addSubview(summaryLabel)
        topBar.addSubview(collapseButton)
        topBar.addSubview(topSeparator)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = documentView
        scrollView.contentView.postsBoundsChangedNotifications = true

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(clipViewBoundsDidChange(_:)),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )

        addSubview(topBar)
        addSubview(scrollView)

        topBarHeightConstraint = topBar.heightAnchor.constraint(equalToConstant: 28)
        scrollWidthConstraint = scrollView.widthAnchor.constraint(equalToConstant: 480)
        scrollWidthConstraint.priority = .defaultHigh
        scrollHeightConstraint = scrollView.heightAnchor.constraint(equalToConstant: 160)
        scrollHeightConstraint.priority = .defaultHigh

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: topAnchor),
            topBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            topBarHeightConstraint,

            summaryLabel.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 12),
            summaryLabel.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            collapseButton.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -10),
            collapseButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            summaryLabel.trailingAnchor.constraint(lessThanOrEqualTo: collapseButton.leadingAnchor, constant: -8),

            topSeparator.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 10),
            topSeparator.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -10),
            topSeparator.bottomAnchor.constraint(equalTo: topBar.bottomAnchor),
            topSeparator.heightAnchor.constraint(equalToConstant: 0.5),

            scrollView.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollWidthConstraint,
            scrollHeightConstraint
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        candidates: [RimeCandidateItem],
        highlightedOffset: Int,
        hasPreeditHeader: Bool,
        theme: ResolvedGlassTheme,
        animated: Bool,
        onSelect: @escaping (Int) -> Void,
        onDelete: @escaping (Int) -> Void,
        onCollapse: @escaping () -> Void,
        onNeedMore: @escaping () -> Void
    ) {
        onNeedMoreCandidates = onNeedMore

        if hasPreeditHeader {
            topBar.isHidden = true
            topBarHeightConstraint.constant = 0
        } else {
            topBar.isHidden = false
            topBarHeightConstraint.constant = 28
            summaryLabel.font = theme.labelFont
            summaryLabel.textColor = theme.labelTextColor
            summaryLabel.stringValue = "全部候选 · \(candidates.count)"
            collapseButton.applyTheme(theme)
            collapseButton.onClick = onCollapse
            currentSeparatorColor = theme.separatorColor
            applySeparatorColor()
        }

        let previousClipOrigin = scrollView.contentView.bounds.origin

        isReloadingScroll = true
        let metrics = documentView.rebuildCells(
            candidates: candidates,
            highlightedOffset: highlightedOffset,
            columns: Self.columns,
            theme: theme,
            onSelect: onSelect,
            onDelete: onDelete
        )

        let maxVisibleHeight = theme.panelInsets.top + theme.panelInsets.bottom
            + CGFloat(Self.maxVisibleRows) * metrics.rowHeight
            + CGFloat(Self.maxVisibleRows - 1) * metrics.rowSpacing

        scrollWidthConstraint.constant = metrics.contentSize.width
        scrollHeightConstraint.constant = min(metrics.contentSize.height, maxVisibleHeight)

        layoutSubtreeIfNeeded()

        if previousClipOrigin.y > 0 && previousClipOrigin.y < metrics.contentSize.height {
            scrollView.contentView.scroll(to: previousClipOrigin)
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
        isReloadingScroll = false

        documentView.updateHighlight(
            toOffset: highlightedOffset,
            theme: theme,
            animated: animated,
            scrollIntoView: highlightedOffset >= 0 && highlightedOffset < candidates.count
        )
    }

    func updateSelection(toOffset offset: Int, theme: ResolvedGlassTheme, animated: Bool) {
        documentView.updateHighlight(
            toOffset: offset,
            theme: theme,
            animated: animated,
            scrollIntoView: true
        )
    }

    func resetScrollAndPill() {
        documentView.resetPill()
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applySeparatorColor()
    }

    private func applySeparatorColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            topSeparator.layer?.backgroundColor = currentSeparatorColor.cgColor
        }
    }

    @objc private func clipViewBoundsDidChange(_ notification: Notification) {
        guard !isReloadingScroll else { return }
        let visibleBounds = scrollView.contentView.bounds
        let docHeight = documentView.bounds.height
        if docHeight > 0 && visibleBounds.maxY >= docHeight - 64 {
            onNeedMoreCandidates?()
        }
    }
}

@MainActor
final class PanelContentHostView: NSView {
    enum Mode: Equatable {
        case horizontal
        case vertical
        case grid
    }

    private let rootStack = NSStackView()
    private let depthVeilLayer = CAGradientLayer()
    private let rimOverlayView = TopLitRimOverlayView(frame: .zero)

    let preeditHeaderView = PreeditHeaderView(frame: .zero)
    let horizontalView = HorizontalCandidateBarView(frame: .zero)
    let verticalView = VerticalCandidateListView(frame: .zero)
    let gridView = ExpandableCandidateGridView(frame: .zero)

    private var activeWidthConstraints: [NSLayoutConstraint] = []
    private(set) var currentMode: Mode?
    private var scrollDeltaAccumulator: CGFloat = 0

    private var faithfulBackgroundColor: NSColor?
    private var faithfulBorderColor: NSColor?
    private var faithfulBorderWidth: CGFloat = 0.75
    private var solidFallbackBackgroundColor: NSColor?
    private var separatedTintOverlayColor: NSColor?
    private var usesNativeGlassDepthOverlay: Bool = true
    private var isClearGlass: Bool = false
    private var increaseContrast: Bool = false
    private var surfaceCornerRadius: CGFloat = 18

    var onScrollPage: ((Bool) -> Void)?
    var onEffectiveAppearanceDidChange: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        depthVeilLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        depthVeilLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        depthVeilLayer.locations = [0.0, 0.48, 1.0]
        layer?.insertSublayer(depthVeilLayer, at: 0)

        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 0
        rootStack.detachesHiddenViews = false
        rootStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(rootStack)
        addSubview(rimOverlayView)
        NSLayoutConstraint.activate([
            rootStack.topAnchor.constraint(equalTo: topAnchor),
            rootStack.bottomAnchor.constraint(equalTo: bottomAnchor),
            rootStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            rootStack.trailingAnchor.constraint(equalTo: trailingAnchor),

            rimOverlayView.topAnchor.constraint(equalTo: topAnchor),
            rimOverlayView.bottomAnchor.constraint(equalTo: bottomAnchor),
            rimOverlayView.leadingAnchor.constraint(equalTo: leadingAnchor),
            rimOverlayView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        if depthVeilLayer.superlayer !== layer {
            layer?.insertSublayer(depthVeilLayer, at: 0)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        depthVeilLayer.frame = bounds
        CATransaction.commit()
    }

    func setActiveMode(_ mode: Mode, showsPreedit: Bool) {
        if currentMode != mode {
            if mode != .horizontal { horizontalView.resetPill() }
            if mode != .vertical { verticalView.resetPill() }
            if mode != .grid { gridView.resetScrollAndPill() }
            currentMode = mode
        }

        NSLayoutConstraint.deactivate(activeWidthConstraints)
        activeWidthConstraints.removeAll()

        rootStack.arrangedSubviews.forEach {
            rootStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        var visibleViews: [NSView] = []
        if showsPreedit {
            visibleViews.append(preeditHeaderView)
        }

        switch mode {
        case .horizontal:
            visibleViews.append(horizontalView)
        case .vertical:
            visibleViews.append(verticalView)
        case .grid:
            visibleViews.append(gridView)
        }

        for view in visibleViews {
            rootStack.addArrangedSubview(view)
            let constraint = view.widthAnchor.constraint(equalTo: rootStack.widthAnchor)
            activeWidthConstraints.append(constraint)
        }
        NSLayoutConstraint.activate(activeWidthConstraints)
    }

    func applySurface(theme: ResolvedGlassTheme, cornerRadius: CGFloat) {
        faithfulBackgroundColor = theme.faithfulBackgroundColor
        faithfulBorderColor = theme.faithfulBorderColor
        faithfulBorderWidth = theme.faithfulBorderWidth
        solidFallbackBackgroundColor = theme.solidFallbackBackgroundColor
        separatedTintOverlayColor = theme.separatedTintOverlayColor
        usesNativeGlassDepthOverlay = theme.usesNativeGlassDepthOverlay
        isClearGlass = theme.isClearGlass
        increaseContrast = theme.increaseContrast
        surfaceCornerRadius = cornerRadius
        updateSurfaceLayer()
    }

    func resetAllPills() {
        horizontalView.resetPill()
        verticalView.resetPill()
        gridView.resetScrollAndPill()
        currentMode = nil
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateSurfaceLayer()
        onEffectiveAppearanceDidChange?()
    }

    override func scrollWheel(with event: NSEvent) {
        guard currentMode != .grid else {
            super.scrollWheel(with: event)
            return
        }

        guard event.momentumPhase.isEmpty else {
            return
        }

        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY
        let primaryDelta = abs(dy) >= abs(dx) ? dy : dx
        guard abs(primaryDelta) > 0.05 else { return }

        scrollDeltaAccumulator += primaryDelta
        let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 18.0 : 0.5

        if scrollDeltaAccumulator <= -threshold {
            scrollDeltaAccumulator = 0
            onScrollPage?(false)
        } else if scrollDeltaAccumulator >= threshold {
            scrollDeltaAccumulator = 0
            onScrollPage?(true)
        }

        if event.phase == .ended || event.phase == .cancelled {
            scrollDeltaAccumulator = 0
        }
    }

    private func updateSurfaceLayer() {
        guard let layer else { return }
        if depthVeilLayer.superlayer !== layer {
            layer.insertSublayer(depthVeilLayer, at: 0)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.cornerRadius = surfaceCornerRadius
        layer.cornerCurve = .continuous
        layer.masksToBounds = true
        layer.borderWidth = 0
        layer.borderColor = nil
        depthVeilLayer.frame = bounds

        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

            if let solidFallback = solidFallbackBackgroundColor {
                layer.backgroundColor = solidFallback.cgColor
                depthVeilLayer.isHidden = true
                rimOverlayView.configure(
                    cornerRadius: surfaceCornerRadius,
                    increaseContrast: increaseContrast
                )
            } else if let faithfulBg = faithfulBackgroundColor {
                layer.backgroundColor = faithfulBg.cgColor
                depthVeilLayer.isHidden = true
                rimOverlayView.configure(
                    cornerRadius: surfaceCornerRadius,
                    increaseContrast: increaseContrast,
                    customBorderColor: faithfulBorderColor,
                    customBorderWidth: faithfulBorderWidth
                )
            } else if let separatedTint = separatedTintOverlayColor {
                layer.backgroundColor = nil
                depthVeilLayer.isHidden = false
                let baseAlpha = separatedTint.alphaComponent
                depthVeilLayer.colors = [
                    separatedTint.withAlphaComponent(min(0.68, baseAlpha * 1.08)).cgColor,
                    separatedTint.withAlphaComponent(baseAlpha * 0.94).cgColor,
                    separatedTint.withAlphaComponent(max(0.16, baseAlpha * 0.86)).cgColor
                ]
                rimOverlayView.configure(
                    cornerRadius: surfaceCornerRadius,
                    increaseContrast: increaseContrast
                )
            } else {
                layer.backgroundColor = nil
                depthVeilLayer.isHidden = !usesNativeGlassDepthOverlay
                if usesNativeGlassDepthOverlay {
                    if isClearGlass {
                        if isDark {
                            depthVeilLayer.colors = [
                                NSColor.black.withAlphaComponent(0.20).cgColor,
                                NSColor.black.withAlphaComponent(0.14).cgColor,
                                NSColor.black.withAlphaComponent(LiquidGlassTokens.Glass.islandFloorTintDefault).cgColor
                            ]
                        } else {
                            depthVeilLayer.colors = [
                                NSColor.white.withAlphaComponent(0.22).cgColor,
                                NSColor.white.withAlphaComponent(0.03).cgColor,
                                NSColor.clear.cgColor
                            ]
                        }
                    } else if isDark {
                        depthVeilLayer.colors = [
                            NSColor.white.withAlphaComponent(0.10).cgColor,
                            NSColor.clear.cgColor,
                            NSColor.black.withAlphaComponent(0.09).cgColor
                        ]
                    } else {
                        depthVeilLayer.colors = [
                            NSColor.white.withAlphaComponent(0.36).cgColor,
                            NSColor(srgbRed: 0.94, green: 0.96, blue: 0.99, alpha: 0.08).cgColor,
                            NSColor(srgbRed: 0.86, green: 0.90, blue: 0.96, alpha: 0.14).cgColor
                        ]
                    }
                }
                rimOverlayView.configure(
                    cornerRadius: surfaceCornerRadius,
                    increaseContrast: increaseContrast
                )
            }
        }
        CATransaction.commit()
    }
}

