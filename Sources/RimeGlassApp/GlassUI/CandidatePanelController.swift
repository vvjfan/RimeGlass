import Cocoa
import QuartzCore
import RimeGlassBridge
import RimeGlassCore

private final class CandidatePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class CandidatePanelController {
    static let shared = CandidatePanelController()

    var onSelectCandidate: ((Int) -> Void)?
    var onHighlightCandidate: ((Int) -> Void)?
    var onDeleteCandidate: ((Int) -> Void)?
    var onChangePage: ((Bool) -> Void)?
    var onRequestMoreCandidates: ((Int, Int) -> [RimeCandidateItem])?

    private(set) var isExpandedGrid: Bool = false

    private let panel: CandidatePanel
    private let glassContainer: NSGlassEffectContainerView
    private let glassView: NSGlassEffectView
    private let contentHostView: PanelContentHostView

    private var lastSnapshot: RimeContextSnapshot?
    private var lastCaretRect: NSRect = .zero
    private var lastAppearance: AppearanceConfiguration = .default
    private var lastPreeditOverride: PreeditDisplayMode?
    private var lastSpringMotionEnabled: Bool = true
    private var isPresented: Bool = false

    private var expandedCandidates: [RimeCandidateItem] = []
    private var gridSelectedOffset: Int = 0
    private var reachedEndOfGridCandidates: Bool = false
    private var isLoadingMoreGrid: Bool = false
    private var forceGridReloadOnNextUpdate: Bool = false

    private static let gridBatchSize = 45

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
        panel.hasShadow = true
        panel.ignoresMouseEvents = false
        panel.hidesOnDeactivate = false

        glassContainer = NSGlassEffectContainerView(frame: initialFrame)
        glassContainer.spacing = LiquidGlassTokens.Glass.groupSpacing
        glassContainer.autoresizingMask = [.width, .height]

        glassView = NSGlassEffectView(frame: initialFrame)
        glassView.style = .regular
        glassView.cornerRadius = 18
        glassView.tintColor = nil
        glassView.autoresizingMask = [.width, .height]

        contentHostView = PanelContentHostView(frame: initialFrame)

        glassView.contentView = contentHostView
        glassContainer.contentView = glassView
        panel.contentView = glassContainer

        contentHostView.onScrollPage = { [weak self] backward in
            self?.onChangePage?(backward)
        }
    }

    func update(
        snapshot: RimeContextSnapshot,
        caretRect: NSRect,
        appearance: AppearanceConfiguration = .default,
        preeditOverride: PreeditDisplayMode? = nil,
        springMotionEnabled: Bool = true
    ) {
        let previousSnapshot = lastSnapshot
        lastCaretRect = caretRect
        lastAppearance = appearance
        lastPreeditOverride = preeditOverride
        lastSpringMotionEnabled = springMotionEnabled

        let theme = GlassThemeRenderer.resolve(appearance: appearance, preeditOverride: preeditOverride)
        let showsPreedit = theme.preeditMode == .panel && !snapshot.preedit.isEmpty

        if snapshot.candidates.isEmpty && !showsPreedit {
            hide()
            return
        }

        let needsGridReload = isExpandedGrid && (
            forceGridReloadOnNextUpdate
            || expandedCandidates.isEmpty
            || previousSnapshot?.preedit != snapshot.preedit
            || !candidatesBelongToExpandedPool(snapshot.candidates)
        )

        lastSnapshot = snapshot
        forceGridReloadOnNextUpdate = false

        if isExpandedGrid {
            if needsGridReload {
                loadInitialGridCandidates(for: snapshot)
            } else {
                syncGridSelectionOffset(from: snapshot)
            }
        }

        renderCurrentState(animateFrameTransition: false)
    }

    func toggleExpandedGrid() {
        setExpandedGrid(!isExpandedGrid)
    }

    func setExpandedGrid(_ expanded: Bool) {
        guard isExpandedGrid != expanded else { return }
        isExpandedGrid = expanded

        if expanded {
            expandedCandidates.removeAll()
            reachedEndOfGridCandidates = false
            gridSelectedOffset = 0
            forceGridReloadOnNextUpdate = true

            if isPresented, let snapshot = lastSnapshot {
                loadInitialGridCandidates(for: snapshot)
                forceGridReloadOnNextUpdate = false
                renderCurrentState(animateFrameTransition: true)
            }
        } else {
            expandedCandidates.removeAll()
            reachedEndOfGridCandidates = false
            gridSelectedOffset = 0
            forceGridReloadOnNextUpdate = false
            contentHostView.gridView.resetScrollAndPill()

            if isPresented, lastSnapshot != nil {
                renderCurrentState(animateFrameTransition: true)
            }
        }
    }

    func moveGridSelection(deltaRow: Int, deltaCol: Int) -> Int? {
        guard isExpandedGrid, !expandedCandidates.isEmpty else {
            return nil
        }

        let columns = ExpandableCandidateGridView.columns
        let currentOffset = max(0, min(gridSelectedOffset, expandedCandidates.count - 1))
        let currentRow = currentOffset / columns
        let currentCol = currentOffset % columns

        if deltaRow < 0 && currentRow + deltaRow < 0 {
            setExpandedGrid(false)
            return nil
        }

        var targetOffset: Int
        if deltaRow != 0 {
            let targetRow = currentRow + deltaRow
            let targetCol = max(0, min(columns - 1, currentCol + deltaCol))
            targetOffset = targetRow * columns + targetCol
        } else {
            targetOffset = max(0, currentOffset + deltaCol)
        }

        if targetOffset >= expandedCandidates.count - columns * 2 {
            loadMoreGridCandidatesIfNeeded(upToOffset: targetOffset)
        }

        guard !expandedCandidates.isEmpty else { return nil }
        targetOffset = max(0, min(targetOffset, expandedCandidates.count - 1))
        gridSelectedOffset = targetOffset

        let theme = GlassThemeRenderer.resolve(appearance: lastAppearance, preeditOverride: lastPreeditOverride)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let animated = lastSpringMotionEnabled && !reduceMotion

        contentHostView.gridView.updateSelection(
            toOffset: targetOffset,
            theme: theme,
            animated: animated
        )

        let absIndex = expandedCandidates[targetOffset].index
        onHighlightCandidate?(absIndex)
        return absIndex
    }

    func hide() {
        isPresented = false
        isExpandedGrid = false
        lastSnapshot = nil
        expandedCandidates.removeAll()
        gridSelectedOffset = 0
        reachedEndOfGridCandidates = false
        forceGridReloadOnNextUpdate = false
        contentHostView.resetAllPills()
        panel.orderOut(nil)
    }

    // MARK: - Rendering & Layout

    private func renderCurrentState(animateFrameTransition: Bool) {
        guard let snapshot = lastSnapshot else { return }

        let theme = GlassThemeRenderer.resolve(appearance: lastAppearance, preeditOverride: lastPreeditOverride)
        let showsPreedit = theme.preeditMode == .panel && !snapshot.preedit.isEmpty
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let shouldAnimatePill = isPresented && lastSpringMotionEnabled && !reduceMotion

        let mode: PanelContentHostView.Mode = if isExpandedGrid {
            .grid
        } else if theme.layoutMode == .vertical {
            .vertical
        } else {
            .horizontal
        }

        let targetCornerRadius = isExpandedGrid ? theme.expandedGridCornerRadius : theme.cornerRadius
        glassView.style = theme.glassStyle
        glassView.tintColor = theme.reduceTransparency ? nil : theme.glassTintColor
        glassView.cornerRadius = targetCornerRadius

        contentHostView.applySurface(theme: theme, cornerRadius: targetCornerRadius)
        contentHostView.setActiveMode(mode, showsPreedit: showsPreedit)

        if showsPreedit {
            contentHostView.preeditHeaderView.configure(
                preedit: snapshot.preedit,
                caretPosition: snapshot.caretPosition,
                theme: theme,
                showsCollapseButton: isExpandedGrid,
                onCollapse: { [weak self] in
                    self?.setExpandedGrid(false)
                }
            )
        }

        let handleSelect: (Int) -> Void = { [weak self] absIndex in
            self?.onSelectCandidate?(absIndex)
        }
        let handleDelete: (Int) -> Void = { [weak self] absIndex in
            self?.forceGridReloadOnNextUpdate = true
            self?.onDeleteCandidate?(absIndex)
        }
        let handlePageChange: (Bool) -> Void = { [weak self] backward in
            self?.onChangePage?(backward)
        }
        let handleExpand: () -> Void = { [weak self] in
            self?.setExpandedGrid(true)
        }
        let handleCollapse: () -> Void = { [weak self] in
            self?.setExpandedGrid(false)
        }

        switch mode {
        case .horizontal:
            let canExpand = computeCanExpand(snapshot: snapshot)
            contentHostView.horizontalView.configure(
                candidates: snapshot.candidates,
                highlightedIndexOnPage: snapshot.highlightedIndexOnPage,
                pageIndex: snapshot.pageIndex,
                isLastPage: snapshot.isLastPage,
                canExpand: canExpand,
                hasPreeditHeader: showsPreedit,
                theme: theme,
                animated: shouldAnimatePill && contentHostView.currentMode == .horizontal,
                onSelect: handleSelect,
                onDelete: handleDelete,
                onChangePage: handlePageChange,
                onExpand: handleExpand
            )

        case .vertical:
            let canExpand = computeCanExpand(snapshot: snapshot)
            contentHostView.verticalView.configure(
                candidates: snapshot.candidates,
                highlightedIndexOnPage: snapshot.highlightedIndexOnPage,
                pageIndex: snapshot.pageIndex,
                isLastPage: snapshot.isLastPage,
                canExpand: canExpand,
                hasPreeditHeader: showsPreedit,
                theme: theme,
                animated: shouldAnimatePill && contentHostView.currentMode == .vertical,
                onSelect: handleSelect,
                onDelete: handleDelete,
                onChangePage: handlePageChange,
                onExpand: handleExpand
            )

        case .grid:
            contentHostView.gridView.configure(
                candidates: expandedCandidates,
                highlightedOffset: gridSelectedOffset,
                hasPreeditHeader: showsPreedit,
                theme: theme,
                animated: shouldAnimatePill && !animateFrameTransition,
                onSelect: handleSelect,
                onDelete: handleDelete,
                onCollapse: handleCollapse,
                onNeedMore: { [weak self] in
                    self?.loadMoreGridCandidatesIfNeeded(upToOffset: nil)
                }
            )
        }

        contentHostView.layoutSubtreeIfNeeded()
        let fittingSize = contentHostView.fittingSize
        let panelSize = NSSize(
            width: max(80, ceil(fittingSize.width)),
            height: max(34, ceil(fittingSize.height))
        )

        let origin = resolvedOrigin(panelSize: panelSize, caretRect: lastCaretRect)
        let targetFrame = NSRect(origin: origin, size: panelSize)

        if animateFrameTransition && isPresented && lastSpringMotionEnabled && !reduceMotion {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(targetFrame, display: true)
            }, completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let finalSize = self.panel.contentView?.bounds.size ?? panelSize
                    self.glassContainer.frame = NSRect(origin: .zero, size: finalSize)
                    self.glassView.frame = NSRect(origin: .zero, size: finalSize)
                    self.glassContainer.layoutSubtreeIfNeeded()
                    self.panel.invalidateShadow()
                }
            })
        } else {
            glassContainer.frame = NSRect(origin: .zero, size: panelSize)
            glassView.frame = NSRect(origin: .zero, size: panelSize)
            panel.setFrame(targetFrame, display: true)
            glassContainer.layoutSubtreeIfNeeded()
            panel.invalidateShadow()
        }

        panel.orderFrontRegardless()
        isPresented = true
    }

    private func computeCanExpand(snapshot: RimeContextSnapshot) -> Bool {
        if !snapshot.isLastPage || snapshot.pageIndex > 0 {
            return true
        }
        guard let loader = onRequestMoreCandidates else {
            return false
        }
        let nextIndex = (snapshot.candidates.last?.index ?? -1) + 1
        return !loader(nextIndex, 1).isEmpty
    }

    // MARK: - Expandable Grid Data Management

    private func loadInitialGridCandidates(for snapshot: RimeContextSnapshot) {
        let fetched = onRequestMoreCandidates?(0, Self.gridBatchSize) ?? []
        if !fetched.isEmpty {
            expandedCandidates = fetched
            reachedEndOfGridCandidates = fetched.count < Self.gridBatchSize
        } else {
            expandedCandidates = snapshot.candidates
            reachedEndOfGridCandidates = snapshot.isLastPage
        }
        syncGridSelectionOffset(from: snapshot)
    }

    private func loadMoreGridCandidatesIfNeeded(upToOffset targetOffset: Int?) {
        guard !isLoadingMoreGrid, !reachedEndOfGridCandidates, let loader = onRequestMoreCandidates else {
            return
        }

        isLoadingMoreGrid = true
        defer { isLoadingMoreGrid = false }

        var appendedAny = false
        while !reachedEndOfGridCandidates {
            let nextStart = (expandedCandidates.last?.index ?? (expandedCandidates.count - 1)) + 1
            let batch = loader(nextStart, Self.gridBatchSize)
            let existingLastIndex = expandedCandidates.last?.index ?? -1
            let freshItems = batch.filter { $0.index > existingLastIndex }

            if freshItems.isEmpty {
                reachedEndOfGridCandidates = true
                break
            }

            expandedCandidates.append(contentsOf: freshItems)
            appendedAny = true

            if batch.count < Self.gridBatchSize {
                reachedEndOfGridCandidates = true
                break
            }

            if let targetOffset, expandedCandidates.count > targetOffset + ExpandableCandidateGridView.columns {
                break
            }

            if targetOffset == nil {
                break
            }
        }

        if appendedAny, isExpandedGrid, isPresented, let snapshot = lastSnapshot {
            let theme = GlassThemeRenderer.resolve(appearance: lastAppearance, preeditOverride: lastPreeditOverride)
            let showsPreedit = theme.preeditMode == .panel && !snapshot.preedit.isEmpty
            contentHostView.gridView.configure(
                candidates: expandedCandidates,
                highlightedOffset: gridSelectedOffset,
                hasPreeditHeader: showsPreedit,
                theme: theme,
                animated: false,
                onSelect: { [weak self] absIndex in
                    self?.onSelectCandidate?(absIndex)
                },
                onDelete: { [weak self] absIndex in
                    self?.forceGridReloadOnNextUpdate = true
                    self?.onDeleteCandidate?(absIndex)
                },
                onCollapse: { [weak self] in
                    self?.setExpandedGrid(false)
                },
                onNeedMore: { [weak self] in
                    self?.loadMoreGridCandidatesIfNeeded(upToOffset: nil)
                }
            )
            contentHostView.layoutSubtreeIfNeeded()
        }
    }

    private func candidatesBelongToExpandedPool(_ pageCandidates: [RimeCandidateItem]) -> Bool {
        guard !pageCandidates.isEmpty, !expandedCandidates.isEmpty else {
            return pageCandidates.isEmpty && expandedCandidates.isEmpty
        }
        for candidate in pageCandidates {
            guard let matched = expandedCandidates.first(where: { $0.index == candidate.index }),
                  matched == candidate else {
                return false
            }
        }
        return true
    }

    private func syncGridSelectionOffset(from snapshot: RimeContextSnapshot) {
        guard !expandedCandidates.isEmpty else {
            gridSelectedOffset = 0
            return
        }
        if snapshot.highlightedIndexOnPage >= 0 && snapshot.highlightedIndexOnPage < snapshot.candidates.count {
            let absIndex = snapshot.candidates[snapshot.highlightedIndexOnPage].index
            if let offset = expandedCandidates.firstIndex(where: { $0.index == absIndex }) {
                gridSelectedOffset = offset
                return
            }
        }
        gridSelectedOffset = max(0, min(gridSelectedOffset, expandedCandidates.count - 1))
    }

    // MARK: - Caret Positioning & Screen Clamping

    private func resolvedOrigin(panelSize: NSSize, caretRect: NSRect) -> NSPoint {
        let fallbackOrigin = NSEvent.mouseLocation
        let hasValidCaret = caretRect != .zero
            && caretRect.origin.x.isFinite
            && caretRect.origin.y.isFinite
            && caretRect.size.width.isFinite
            && caretRect.size.height.isFinite

        let anchorRect = hasValidCaret
            ? caretRect
            : NSRect(x: fallbackOrigin.x, y: fallbackOrigin.y, width: 1, height: 18)

        let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchorRect) || $0.frame.contains(anchorRect.origin) })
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
            let aboveY = anchorRect.maxY + 6
            if aboveY + panelSize.height <= visibleFrame.maxY - 8 {
                y = aboveY
            } else {
                y = max(visibleFrame.minY + 8, visibleFrame.maxY - panelSize.height - 8)
            }
        }
        if y + panelSize.height > visibleFrame.maxY - 8 {
            y = max(visibleFrame.minY + 8, visibleFrame.maxY - panelSize.height - 8)
        }

        return NSPoint(x: round(x), y: round(y))
    }
}
