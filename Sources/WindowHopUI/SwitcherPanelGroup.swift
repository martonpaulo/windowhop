import AppKit
import WindowHopKit
import WindowHopSupport

/// One session's panels: exactly one per target display, presenting the command
/// surface `SwitcherController` already used against a single panel.
///
/// Mirrored panels are identical by construction. They share one grid (derived
/// from the most constrained display) and one selection, because `SwitcherState`
/// tracks a single column count for arrow navigation — per-display grids would
/// make the arrow keys mean different things depending on which display the user
/// is looking at.
///
/// Callbacks are index-based, so which panel a click came from is irrelevant to
/// the controller and is deliberately not reported.
///
/// The selection announcement is posted here, once, rather than by each panel:
/// every mirrored panel posting it would speak one change once per display.
@MainActor
public final class SwitcherPanelGroup {
    public var onItemClicked: ((Int) -> Void)?
    public var onItemCloseRequested: ((Int) -> Void)?
    public var onSettingsRequested: (() -> Void)?
    public var onPreviewPermissionRequested: (() -> Void)?

    private var panels: [SwitcherPanel] = []
    /// The list the panels present, so a selection index resolves to the same
    /// window the controller will activate.
    private var items: [SwitcherItem] = []
    /// The search the panels present, so a change of its text is spoken once (#208).
    private var search: ShownSearch?
    private let preferences: Preferences
    private let previews: any PreviewCache
    private let announcer: SelectionAnnouncer

    /// Grid geometry of the current layout, for 2D arrow-key navigation. Every
    /// panel reports the same value; the first one is authoritative.
    public var columnsPerRow: Int { panels.first?.columnsPerRow ?? 1 }

    /// The scale a capture must satisfy to look sharp on every target display.
    public private(set) var captureScale: CGFloat = 2

    public convenience init(preferences: Preferences, previews: any PreviewCache) {
        self.init(
            preferences: preferences, previews: previews,
            announcer: SelectionAnnouncer(preferences: preferences))
    }

    init(preferences: Preferences, previews: any PreviewCache, announcer: SelectionAnnouncer) {
        self.preferences = preferences
        self.previews = previews
        self.announcer = announcer
    }

    /// Rebuilds the panel set for the displays this session targets.
    ///
    /// Called at session start, before `show`. Panels are recreated only when the
    /// target set changes, so a repeated session on the same displays reuses its
    /// panels and their warm tile pools.
    package func prepare(
        for targets: [(descriptor: DisplayDescriptor, screen: NSScreen)],
        tileCount: Int,
        metrics: SwitcherTileView.Metrics,
        fixedStyle: AppearanceMode? = nil
    ) {
        let descriptors = targets.map(\.descriptor)
        captureScale = SwitcherGridCapacity.captureScale(descriptors, fallback: 2)

        let limits = sharedLimits(for: descriptors, tileCount: tileCount, metrics: metrics)
        resizePool(to: targets.count)
        for (panel, target) in zip(panels, targets) {
            panel.placementScreen = target.screen
            panel.fixedStyle = fixedStyle
            panel.sharedColumnLimit = limits.columns
            panel.sharedRowLimit = limits.rows
            panel.sharedVisibleWidth = limits.width
        }
    }

    /// The grid every mirrored panel must use, taken from the narrowest and
    /// shortest target so the identical layout fits on all of them.
    private func sharedLimits(
        for descriptors: [DisplayDescriptor],
        tileCount: Int,
        metrics: SwitcherTileView.Metrics
    ) -> (columns: Int?, rows: Int?, width: CGFloat?) {
        guard descriptors.count > 1,
            let extent = SwitcherGridCapacity.mostConstrainedExtent(descriptors)
        else {
            // a single panel has nothing to agree with and keeps its own capacity
            return (nil, nil, nil)
        }
        let tileSize = metrics.tileSize
        // the same padding every panel lays out with (#142)
        let padding = CGFloat(preferences.panelPadding)
        let columns = SwitcherGridCapacity.columns(
            visibleWidth: extent.width,
            tileWidth: tileSize.width,
            spacing: metrics.columnSpacing,
            padding: padding,
            maxWidthFraction: DesignTokens.panelMaxWidthFraction,
            tileCount: tileCount)
        let rows = SwitcherGridCapacity.maxVisibleRows(
            visibleHeight: extent.height,
            tileHeight: tileSize.height,
            rowSpacing: metrics.rowSpacing,
            padding: padding,
            maxHeightFraction: DesignTokens.panelMaxHeightFraction)
        // every mirrored List row is capped by the same, narrowest width (#147)
        return (columns, rows, extent.width)
    }

    private func resizePool(to count: Int) {
        while panels.count > count {
            let panel = panels.removeLast()
            panel.hide()
        }
        while panels.count < count {
            panels.append(makePanel())
        }
    }

    private func makePanel() -> SwitcherPanel {
        let panel = SwitcherPanel(preferences: preferences, previews: previews)
        panel.onItemClicked = { [weak self] index in self?.onItemClicked?(index) }
        panel.onItemCloseRequested = { [weak self] index in self?.onItemCloseRequested?(index) }
        panel.onSettingsRequested = { [weak self] in self?.onSettingsRequested?() }
        panel.onPreviewPermissionRequested = { [weak self] in
            self?.onPreviewPermissionRequested?()
        }
        return panel
    }

    // MARK: - Fanned-out commands

    public func show(
        items: [SwitcherItem],
        selectedIndex: Int,
        search: ShownSearch? = nil,
        presentationMode: SwitcherPresentationMode
    ) {
        self.items = items
        self.search = search
        for panel in panels {
            panel.show(
                items: items, selectedIndex: selectedIndex, search: search, presentationMode: presentationMode)
        }
        announcer.reset()
        if let search {
            announce(search, selectedIndex: selectedIndex)
        } else {
            announceItem(at: selectedIndex)
        }
    }

    private func announce(_ search: ShownSearch?, selectedIndex: Int) {
        guard !panels.isEmpty else { return }
        announcer.announce(
            search, found: items.count, selected: items.indices.contains(selectedIndex) ? items[selectedIndex] : nil)
    }

    public func presentAgain(presentationMode: SwitcherPresentationMode) {
        for panel in panels { panel.presentAgain(presentationMode: presentationMode) }
    }

    public func update(items: [SwitcherItem], selectedIndex: Int, search: ShownSearch? = nil) {
        let textChanged = search?.text != self.search?.text
        self.items = items
        self.search = search
        for panel in panels { panel.update(items: items, selectedIndex: selectedIndex, search: search) }
        if textChanged {
            announce(search, selectedIndex: selectedIndex)
            return
        }
        // reconciliation can move the selection to another window without any
        // navigation; the spoken target must follow what confirmation activates
        guard !panels.isEmpty, items.indices.contains(selectedIndex) else { return }
        announcer.announceIfChanged(items[selectedIndex])
    }

    public func select(_ index: Int) {
        for panel in panels { panel.select(index) }
        announceItem(at: index)
    }

    private func announceItem(at index: Int) {
        guard !panels.isEmpty, items.indices.contains(index) else { return }
        announcer.announce(items[index])
    }

    public func updatePreview(id: AnyHashable, image: NSImage) {
        for panel in panels { panel.updatePreview(id: id, image: image) }
    }

    public func updatePreviewUnavailable(id: AnyHashable) {
        for panel in panels { panel.updatePreviewUnavailable(id: id) }
    }

    public func setPreviewPermissionStatus(_ status: ScreenRecordingStatus) {
        for panel in panels { panel.setPreviewPermissionStatus(status) }
    }

    public func showExpandedPreview(id: AnyHashable, image: NSImage) {
        for panel in panels { panel.showExpandedPreview(id: id, image: image) }
    }

    /// The window expanded on the panels, or nil while they show the grid.
    /// Mirrored panels stay identical, so the first panel answers for all.
    public var expandedPreviewID: AnyHashable? { panels.first?.expandedPreviewID }

    public func hideExpandedPreview() {
        for panel in panels { panel.hideExpandedPreview() }
    }

    /// Hides every panel. Ending a session must leave nothing on any display.
    public func hide() {
        for panel in panels { panel.hide() }
        items = []
        search = nil
        announcer.reset()
    }

    /// Ends every view's hold on preview images once a session is over.
    public func releasePreviewContent() {
        for panel in panels { panel.releasePreviewContent() }
    }

    // MARK: - Testing

    var panelCountForTesting: Int { panels.count }
    func panelForTesting(at index: Int) -> SwitcherPanel? {
        index < panels.count ? panels[index] : nil
    }
}
