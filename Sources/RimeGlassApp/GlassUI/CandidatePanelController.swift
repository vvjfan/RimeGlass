import Cocoa
import RimeGlassBridge

private final class CandidatePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class CandidatePanelController {
    static let shared = CandidatePanelController()

    private let panel: CandidatePanel
    private let glassContainer: NSGlassEffectContainerView
    private let glassView: NSGlassEffectView
    private let candidatesStack: NSStackView

    private init() {
        let initialFrame = NSRect(x: 0, y: 0, width: 320, height: 44)
        panel = CandidatePanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = false

        glassContainer = NSGlassEffectContainerView(frame: initialFrame)
        glassContainer.spacing = 8

        glassView = NSGlassEffectView(frame: initialFrame)
        glassView.style = .regular
        glassView.cornerRadius = 18
        glassView.tintColor = nil

        candidatesStack = NSStackView()
        candidatesStack.orientation = .horizontal
        candidatesStack.alignment = .firstBaseline
        candidatesStack.spacing = 10
        candidatesStack.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        candidatesStack.translatesAutoresizingMaskIntoConstraints = false

        glassView.contentView = candidatesStack
        glassContainer.contentView = glassView
        panel.contentView = glassContainer
    }

    func update(snapshot: RimeContextSnapshot, caretRect: NSRect) {
        candidatesStack.arrangedSubviews.forEach {
            candidatesStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        for (index, candidate) in snapshot.candidates.enumerated() {
            let isHighlighted = index == snapshot.highlightedIndexOnPage
            let pill = makeCandidateView(number: index + 1, candidate: candidate, isHighlighted: isHighlighted)
            candidatesStack.addArrangedSubview(pill)
        }

        candidatesStack.layoutSubtreeIfNeeded()
        let fittingSize = candidatesStack.fittingSize
        let panelSize = NSSize(
            width: max(80, ceil(fittingSize.width)),
            height: max(36, ceil(fittingSize.height))
        )

        let origin = resolvedOrigin(panelSize: panelSize, caretRect: caretRect)
        let targetFrame = NSRect(origin: origin, size: panelSize)
        glassContainer.frame = NSRect(origin: .zero, size: panelSize)
        glassView.frame = NSRect(origin: .zero, size: panelSize)
        panel.setFrame(targetFrame, display: true)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    private func makeCandidateView(number: Int, candidate: RimeCandidateItem, isHighlighted: Bool) -> NSView {
        let container = NSStackView()
        container.orientation = .horizontal
        container.alignment = .firstBaseline
        container.spacing = 4
        container.edgeInsets = NSEdgeInsets(top: 3, left: 7, bottom: 3, right: 7)
        container.wantsLayer = true
        container.layer?.cornerRadius = 11

        if isHighlighted {
            container.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.85).cgColor
        }

        let numLabel = NSTextField(labelWithString: "\(number)")
        numLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        numLabel.textColor = isHighlighted ? .white.withAlphaComponent(0.88) : .secondaryLabelColor

        let wordLabel = NSTextField(labelWithString: candidate.text)
        wordLabel.font = .systemFont(ofSize: 16, weight: isHighlighted ? .medium : .regular)
        wordLabel.textColor = isHighlighted ? .white : .labelColor

        container.addArrangedSubview(numLabel)
        container.addArrangedSubview(wordLabel)

        if let comment = candidate.comment, !comment.isEmpty {
            let commentLabel = NSTextField(labelWithString: comment)
            commentLabel.font = .systemFont(ofSize: 12, weight: .regular)
            commentLabel.textColor = isHighlighted ? .white.withAlphaComponent(0.82) : .tertiaryLabelColor
            container.addArrangedSubview(commentLabel)
        }

        return container
    }

    private func resolvedOrigin(panelSize: NSSize, caretRect: NSRect) -> NSPoint {
        let fallbackOrigin = NSEvent.mouseLocation
        let anchorRect = caretRect == .zero
            ? NSRect(x: fallbackOrigin.x, y: fallbackOrigin.y, width: 1, height: 18)
            : caretRect

        let screen = NSScreen.screens.first(where: { $0.frame.contains(anchorRect.origin) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var x = anchorRect.minX
        var y = anchorRect.minY - panelSize.height - 6

        if x + panelSize.width > visibleFrame.maxX - 8 {
            x = visibleFrame.maxX - panelSize.width - 8
        }
        if x < visibleFrame.minX + 8 {
            x = visibleFrame.minX + 8
        }
        if y < visibleFrame.minY + 8 {
            y = min(visibleFrame.maxY - panelSize.height - 8, anchorRect.maxY + 6)
        }
        return NSPoint(x: x, y: y)
    }
}
