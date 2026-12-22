import AppKit
import WindowHopKit
import WindowHopSupport

/// NSView normally ignores a child's descendants outside that child's bounds.
/// Close is intentionally centered on the canvas corner, so the document view
/// explicitly forwards hits within its clip-safe overlay gutter.
private final class SwitcherTilesContainerView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        for case let tile as SwitcherTileView in subviews.reversed() where !tile.isHidden {
            if let hit = tile.closeControlHitTest(convert(point, to: tile)) {
                return hit
            }
        }
        return super.hitTest(point)
    }
}

private final class SwitcherPanelHostView: NSView {
    var onHoverChanged: ((Bool) -> Void)?
    private var trackingArea: NSTrackingArea?
    private(set) var isPointerInside = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        setPointerInside(true)
    }

    override func mouseExited(with event: NSEvent) {
        setPointerInside(false)
    }

    func refreshPointerLocation() {
        guard let window else {
            setPointerInside(false)
            return
        }
        setPointerInside(
            bounds.contains(
                convert(
                    window.mouseLocationOutsideOfEventStream, from: nil)))
    }

    func setPointerInside(_ value: Bool) {
        guard isPointerInside != value else { return }
        isPointerInside = value
        onHoverChanged?(value)
    }
}

public enum SwitcherPresentationMode: Equatable {
    case cycling
    case persistent
}

/// The switcher: a compact, non-activating panel centered on the active display.
/// A fixed-size grid of tiles — one per window — in either App Icons or Window
/// Previews appearance, or one row per window in List. Above them, once a person types,
/// the text that filters them (#208). No theme options. System
/// materials and semantic colors keep it correct in Light/Dark Mode, Increase
/// Contrast, and Reduce Transparency.
public final class SwitcherPanel: NSPanel {
    public var onItemClicked: ((Int) -> Void)?
    /// Hover close control on a tile; routes through the same confirmation as Delete.
    public var onItemCloseRequested: ((Int) -> Void)?
    /// The panel-chrome gear control (and ⌘, while a session is open).
    public var onSettingsRequested: (() -> Void)?
    /// One panel-level action when all preview capture is permission-blocked.
    public var onPreviewPermissionRequested: (() -> Void)?

    /// Transparent overflow host. The visible panel occupies only
    /// `panelBackgroundView`; global controls may extend into the host without
    /// changing the panel's internal layout.
    private let hostView = SwitcherPanelHostView()
    private var panelBackgroundView: NSView!
    /// Everything inside the visible panel background (the preview grid).
    private let chromeView = NSView()
    private let scrollView = NSScrollView()
    private let tilesContainer = SwitcherTilesContainerView()
    private let settingsButton = NSButton()
    private let permissionButton = NSButton()
    private let expandedPreviewView = ExpandedPreviewView()
    private let searchView = SwitcherSearchView()
    private let noMatchView = SwitcherNoMatchView()
    /// The search the panel shows, or nil: then its layout knows nothing of one (#208).
    private var search: ShownSearch?
    /// Pooled tiles; index i shows item i. A refresh reuses each window's tile
    /// and reconfigures only tiles whose data changed (TileReusePlan).
    private var tilePool: [SwitcherTileView] = []
    private var visibleTileCount = 0
    private var selectedIndex = 0
    private let preferences: Preferences
    /// The warm cache a tile shows first, before its live capture arrives.
    private let previews: any PreviewCache
    private var mode = AppearanceMode.appIcons
    /// The session's own style, or nil for the chosen one (`SwitcherScope.fixedStyle`).
    var fixedStyle: AppearanceMode?
    private var items: [SwitcherItem] = []
    private var itemIds: [AnyHashable] = []
    /// Per-window acquisition state for the session. Tiles are pooled by
    /// position, so failure and permission state must not live on them.
    private var availability = PreviewAvailability<AnyHashable>()
    /// The window whose expanded preview is on screen, or nil for the grid.
    public private(set) var expandedPreviewID: AnyHashable?
    private var presentationMode = SwitcherPresentationMode.cycling
    private var accessibilityDisplayObserver: NSObjectProtocol?
    /// Grid geometry of the current layout, for 2D arrow-key navigation.
    public private(set) var columnsPerRow = 1

    /// The display this panel draws on. `SwitcherPanelGroup` sets it for every
    /// session; nil falls back to the first screen, which is what the offscreen
    /// render harness uses and what a single-display Mac resolves to anyway.
    /// `NSScreen.main` is deliberately not the fallback: it is documented to
    /// misreport the active screen (see `DisplayRegistry.pointerDisplayID`).
    public var placementScreen: NSScreen?

    /// Grid limits shared by every mirrored panel, so all of them show an
    /// identical grid and `columnsPerRow` stays one authoritative value for
    /// arrow-key navigation. nil means "use this display's own capacity".
    public var sharedColumnLimit: Int?
    public var sharedRowLimit: Int?
    /// The most constrained display's visible width, so every mirrored List
    /// panel caps its rows to the same width (#147). nil: this display's own.
    public var sharedVisibleWidth: CGFloat?
    /// Whether the last `show` flashed the scrollers because the tiles overflow.
    private(set) var flashedScrollers = false

    private var layoutScreen: NSScreen? { placementScreen ?? NSScreen.screens.first }

    /// The preview area a tile offers in Window Previews mode, for capture
    /// sizing and the cache's size tag. Tab counts never change the canvas.
    public static func previewContentSize(canvasWidth: CGFloat) -> NSSize {
        NSSize(width: canvasWidth, height: DesignTokens.previewContentHeight(width: canvasWidth))
    }

    /// What a tile capture is taken for under `preferences`: the canvas of the
    /// thumbnail width (#140) and the scaling (#146). The panel's cache lookup
    /// and both session starts read this one value.
    public static func tileCaptureSpec(_ preferences: Preferences) -> TileCaptureSpec {
        TileCaptureSpec(
            targetSize: previewContentSize(canvasWidth: CGFloat(preferences.thumbnailWidth)),
            scaling: preferences.previewScaling)
    }

    public static var expandedPreviewContentSize: NSSize {
        NSSize(
            width: DesignTokens.expandedPreviewMinimumWidth
                - DesignTokens.expandedPreviewPanelInset * 2,
            height: DesignTokens.expandedPreviewMinimumHeight
                - DesignTokens.expandedPreviewPanelInset * 2
                - DesignTokens.expandedPreviewTitleHeight)
    }

    /// `rasterizableBackground` is for the offscreen render harness only: the
    /// glass background cannot be rasterized with cacheDisplay (it
    /// draws empty), so layout renders use the visual-effect fallback instead.
    public init(
        preferences: Preferences, previews: any PreviewCache,
        rasterizableBackground: Bool = false
    ) {
        self.preferences = preferences
        self.previews = previews
        super.init(
            contentRect: .zero,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false)
        isFloatingPanel = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        animationBehavior = .none
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false

        // The native switcher's background. On macOS 26+ that is the system
        // glass material (NSGlassEffectView — blur, vibrancy, and edge
        // treatment come from AppKit, never a hardcoded color); older systems
        // fall back to the closest visual-effect material. Both respect
        // Reduce Transparency and Increase Contrast automatically.
        chromeView.autoresizingMask = [.width, .height]
        panelBackgroundView = Self.makeBackgroundView(
            wrapping: chromeView,
            rasterizable: rasterizableBackground)
        hostView.addSubview(panelBackgroundView)
        contentView = hostView
        // a render or test panel is drawn into a bitmap, never seen: ordering
        // it front must not flash it on the user's screen
        if rasterizableBackground { alphaValue = 0 }

        scrollView.drawsBackground = false
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.horizontalScrollElasticity = .none
        scrollView.verticalScrollElasticity = .none
        scrollView.documentView = tilesContainer
        chromeView.addSubview(scrollView)

        expandedPreviewView.isHidden = true
        chromeView.addSubview(expandedPreviewView)
        searchView.isHidden = true
        chromeView.addSubview(searchView)
        noMatchView.isHidden = true
        chromeView.addSubview(noMatchView)

        // Global panel action: contextual during held cycling, persistent for
        // Open WindowHop sessions, and never measured as part of the grid.
        settingsButton.image = NSImage(
            systemSymbolName: "gearshape.circle.fill",
            accessibilityDescription: String(localized: "WindowHop Settings"))?
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(
                    pointSize: DesignTokens.chromeButtonSymbolSize,
                    weight: .semibold
                )
                .applying(
                    .init(paletteColors: [
                        DesignTokens.overlayGlyphColor,
                        DesignTokens.overlayCircleColor,
                    ])))
        settingsButton.isBordered = false
        settingsButton.imagePosition = .imageOnly
        settingsButton.target = self
        settingsButton.action = #selector(settingsClicked)
        settingsButton.toolTip = String(localized: "WindowHop Settings (⌘,)")
        settingsButton.setAccessibilityLabel(String(localized: "WindowHop Settings"))
        settingsButton.alphaValue = 0
        settingsButton.isEnabled = false
        settingsButton.setAccessibilityHidden(true)
        hostView.addSubview(settingsButton)
        hostView.onHoverChanged = { [weak self] _ in
            self?.updateSettingsButtonVisibility(animated: true)
        }

        permissionButton.image = NSImage(
            systemSymbolName: "lock.shield.fill",
            accessibilityDescription: String(localized: "Screen Recording permission required"))?
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(
                    pointSize: DesignTokens.permissionGlyphSymbolSize,
                    weight: .semibold
                )
                .applying(
                    .init(paletteColors: [
                        DesignTokens.overlayGlyphColor,
                        DesignTokens.overlayCircleColor,
                    ])))
        permissionButton.isBordered = false
        permissionButton.imagePosition = .imageOnly
        permissionButton.target = self
        permissionButton.action = #selector(permissionClicked)
        permissionButton.toolTip = String(localized: "Screen Recording permission required — Open System Settings")
        permissionButton.setAccessibilityLabel(
            String(localized: "Screen Recording permission required. Open System Settings"))
        permissionButton.isHidden = true
        hostView.addSubview(permissionButton)

        chromeView.setAccessibilityElement(true)
        chromeView.setAccessibilityRole(.list)
        chromeView.setAccessibilityLabel(String(localized: "WindowHop window switcher"))

        accessibilityDisplayObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                for tile in self.tilePool.prefix(self.visibleTileCount) {
                    tile.refreshMotionPreference()
                }
                self.updateSettingsButtonVisibility(animated: false)
            }
        }

        // pre-warm the tile pool off the first-trigger latency path; tiles beyond
        // this grow the pool once and are then reused forever
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            while self.tilePool.count < 24 {
                self.tilePool.append(self.makeTile())
            }
        }
    }

    isolated deinit {
        if let accessibilityDisplayObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(accessibilityDisplayObserver)
        }
    }

    /// The panel background: system glass, or a visual-effect stand-in when
    /// the offscreen render harness needs something it can rasterize.
    private static func makeBackgroundView(
        wrapping content: NSView,
        rasterizable: Bool
    ) -> NSView {
        if !rasterizable {
            let glass = NSGlassEffectView()
            glass.cornerRadius = DesignTokens.panelCornerRadius
            glass.contentView = content
            return glass
        }
        let effectView = NSVisualEffectView()
        effectView.material = DesignTokens.panelMaterial
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = DesignTokens.panelCornerRadius
        effectView.layer?.cornerCurve = .continuous
        effectView.layer?.masksToBounds = true
        content.frame = effectView.bounds
        effectView.addSubview(content)
        return effectView
    }

    public func show(
        items: [SwitcherItem],
        selectedIndex: Int,
        search: ShownSearch? = nil,
        presentationMode: SwitcherPresentationMode
    ) {
        self.presentationMode = presentationMode
        hostView.setPointerInside(false)
        availability.beginSession()
        // a new session re-reads every preview and acquisition state, so no
        // tile may be skipped as unchanged
        for tile in tilePool { tile.releasePreviewContent() }
        update(items: items, selectedIndex: selectedIndex, search: search)
        orderFrontRegardless()
        // overlay scrollers hide at rest, so a list cut at a row edge would
        // not say that more windows follow: show them once
        flashedScrollers = tilesContainer.frame.height > scrollView.contentView.bounds.height
        if flashedScrollers { scrollView.flashScrollers() }
        hostView.refreshPointerLocation()
        updateSettingsButtonVisibility(animated: false)
        Log.panel.debug(
            """
            panel shown: \(items.count, privacy: .public) tiles \
            (\(self.mode.rawValue, privacy: .public)), \
            frame \(String(describing: self.frame), privacy: .public)
            """)
    }

    /// Re-presents the panel after a confirmation dialog hid it.
    public func presentAgain(presentationMode: SwitcherPresentationMode) {
        self.presentationMode = presentationMode
        orderFrontRegardless()
        hostView.refreshPointerLocation()
        updateSettingsButtonVisibility(animated: false)
    }

    public func update(items: [SwitcherItem], selectedIndex index: Int, search: ShownSearch? = nil) {
        mode = fixedStyle ?? preferences.appearanceMode
        // An unrelated metadata or list refresh must not collapse an expanded
        // preview: only losing the window, the selection or the mode does.
        let selectedID = index >= 0 && index < items.count ? items[index].id : nil
        let stillExpanded = expandedPreviewID.flatMap { id -> SwitcherItem? in
            guard mode.supportsExpandedPreview, id == selectedID else { return nil }
            return items.first { $0.id == id }
        }
        self.items = items
        self.search = search
        if let search { searchView.configure(search, found: items.count) }
        searchView.isHidden = search == nil
        noMatchView.isHidden = search == nil || !items.isEmpty
        selectedIndex = index
        itemIds = items.map { $0.id }
        availability.retain(itemIds)
        rebuildTiles(items: items)
        if let stillExpanded {
            expandedPreviewView.updateMetadata(
                item: stillExpanded, titleTruncation: preferences.titleTruncation)
            layoutExpandedPreview()
        } else {
            collapseExpandedPreview()
            layoutOnPlacementScreen(tileCount: items.count)
        }
        applySelection()
    }

    public func select(_ index: Int) {
        selectedIndex = index
        applySelection()
    }

    /// A capture arrived for a window in the open session: fill in tiles that
    /// had no snapshot, or crossfade a cached snapshot to the fresh one.
    /// Delivery is keyed by the window's stable id — never by tile position —
    /// so a preview can never land on another window's card.
    public func updatePreview(id: AnyHashable, image: NSImage) {
        guard let index = itemIds.firstIndex(of: id) else { return }
        availability.captureSucceeded(id)
        guard index < visibleTileCount else { return }
        tilePool[index].setPreview(image, fadeIn: true)
    }

    /// A capture could not be produced for this window and no cached image is
    /// available. The tile keeps its fixed geometry and shows a semantic
    /// fallback instead of looking empty or broken.
    public func updatePreviewUnavailable(id: AnyHashable) {
        guard let index = itemIds.firstIndex(of: id) else { return }
        // recorded per window, so a later list refresh keeps showing it
        availability.captureFailed(id)
        guard index < visibleTileCount else { return }
        tilePool[index].setPreviewPresentation(
            availability.presentation(for: id, hasImage: false))
    }

    /// Applies one permission state to every preview canvas and exposes a
    /// single global action instead of repeating a button on each card.
    public func setPreviewPermissionStatus(_ status: ScreenRecordingStatus) {
        availability.permissionChanged(authorized: status.isAuthorized)
        guard mode.capturesWindowPreviews else {
            permissionButton.isHidden = true
            return
        }
        permissionButton.isHidden = status.isAuthorized
        layoutSearchField()
        for (id, tile) in zip(itemIds, tilePool.prefix(visibleTileCount)) {
            // a tile holding an image ignores this; the others follow the
            // per-window state, so a recorded failure survives a regrant
            tile.setPreviewPresentation(availability.presentation(for: id, hasImage: false))
        }
    }

    /// Shows the latest available snapshot at a larger size inside WindowHop,
    /// or repaints the one already showing. This method performs no
    /// application/window action.
    public func showExpandedPreview(id: AnyHashable, image: NSImage) {
        guard mode.supportsExpandedPreview,
            let item = items.first(where: { $0.id == id })
        else { return }
        let wasShowing = expandedPreviewID == id
        expandedPreviewID = id
        expandedPreviewView.badgeStyle = preferences.previewBadgeStyle
        expandedPreviewView.configure(
            item: item, image: image, titleTruncation: preferences.titleTruncation)
        if !wasShowing {
            expandedPreviewView.isHidden = false
            scrollView.isHidden = true
        }
        // a repaint can bring a differently shaped snapshot, and the canvas
        // takes its shape from the image
        layoutExpandedPreview()
    }

    public func hideExpandedPreview() {
        guard expandedPreviewID != nil else { return }
        collapseExpandedPreview()
        layoutOnPlacementScreen(tileCount: visibleTileCount)
    }

    /// Returns to the grid without re-laying out the window; callers pick the
    /// layout that suits them.
    private func collapseExpandedPreview() {
        expandedPreviewID = nil
        expandedPreviewView.isHidden = true
        expandedPreviewView.releaseImage()
        scrollView.isHidden = false
    }

    public func hide() {
        hostView.setPointerInside(false)
        orderOut(nil)
    }

    /// Drops every preview image the views hold. Called when a session ends
    /// (not from `hide()`, which a close confirmation uses mid-session): the
    /// provider cache stays the only warm owner between sessions, and the
    /// next `show` reloads visible tiles from it.
    public func releasePreviewContent() {
        for tile in tilePool { tile.releasePreviewContent() }
        expandedPreviewView.releaseImage()
    }

    // MARK: - Layout

    /// A hidden tile, wired to report its current position: tiles move between
    /// pool slots when the list changes, so no callback may capture an index.
    private func makeTile() -> SwitcherTileView {
        let tile = SwitcherTileView()
        tile.isHidden = true
        tile.onClick = { [weak self, weak tile] in
            guard let self, let index = self.visibleIndex(of: tile) else { return }
            self.onItemClicked?(index)
        }
        tile.onCloseRequest = { [weak self, weak tile] in
            guard let self, let index = self.visibleIndex(of: tile) else { return }
            self.onItemCloseRequested?(index)
        }
        tilesContainer.addSubview(tile)
        return tile
    }

    private func visibleIndex(of tile: SwitcherTileView?) -> Int? {
        tilePool.prefix(visibleTileCount).firstIndex { $0 === tile }
    }

    /// Keeps each listed window on the tile that already shows it and
    /// reconfigures only tiles whose content changed. A burst of window events
    /// (a window dragged or resized) then costs no tile redraw at all (#119).
    private func rebuildTiles(items: [SwitcherItem]) {
        let showTabCounts = preferences.showTabCounts
        let canvasWidth = CGFloat(preferences.thumbnailWidth)
        let iconSize = CGFloat(preferences.iconSize)
        let titleTruncation = preferences.titleTruncation
        let spec = Self.tileCaptureSpec(preferences)
        let badgeStyle = preferences.previewBadgeStyle
        let contents = items.map {
            SwitcherTileView.Content(
                item: $0, mode: mode, showTabCounts: showTabCounts, canvasWidth: canvasWidth,
                iconSize: iconSize, titleTruncation: titleTruncation, previewScaling: spec.scaling,
                badgeStyle: badgeStyle)
        }
        let plan = TileReusePlan.make(
            current: tilePool.map(\.shown),
            items: zip(items, contents).map { (id: $0.id, content: $1) })
        var reordered: [SwitcherTileView] = []
        reordered.reserveCapacity(max(tilePool.count, items.count))
        for (index, assignment) in plan.assignments.enumerated() {
            let tile = assignment.slot < tilePool.count ? tilePool[assignment.slot] : makeTile()
            let item = items[index]
            if assignment.needsConfigure {
                let cached = previews.cachedPreview(for: item.id, spec: spec)
                tile.configure(
                    item: item,
                    mode: mode,
                    showTabCounts: showTabCounts,
                    canvasWidth: canvasWidth,
                    iconSize: iconSize,
                    titleTruncation: titleTruncation,
                    previewScaling: spec.scaling,
                    badgeStyle: badgeStyle,
                    preview: cached,
                    presentation: availability.presentation(
                        for: item.id, hasImage: cached != nil))
            }
            // a tile that moved or changed windows is no longer under the pointer
            if assignment.needsConfigure || assignment.slot != index {
                tile.resetHoverState()
            }
            tile.isHidden = false
            reordered.append(tile)
        }
        for slot in plan.unusedSlots {
            let tile = tilePool[slot]
            if !tile.isHidden {
                tile.resetHoverState()
                tile.isHidden = true
            }
            // a hidden slot must not keep a removed window's image alive
            tile.releasePreviewContent()
            reordered.append(tile)
        }
        if !reordered.elementsEqual(tilePool, by: ===) {
            tilePool = reordered
            // subview order is the accessibility order of the list: keep it
            // equal to the item order after tiles moved
            tilesContainer.subviews = tilePool
        }
        visibleTileCount = items.count
    }

    private func layoutOnPlacementScreen(tileCount: Int) {
        guard let screen = layoutScreen else { return }
        let padding = CGFloat(preferences.panelPadding)
        let metrics = SwitcherTileView.Metrics.current(preferences, mode: mode)
        var tileSize = metrics.tileSize
        let visibleFrame = screen.visibleFrame
        if mode.usesListLayout {
            // a fixed readable width, capped by the narrowest target (#147)
            tileSize.width = SwitcherGridCapacity.listRowWidth(
                preferred: tileSize.width,
                visibleWidth: min(visibleFrame.width, sharedVisibleWidth ?? visibleFrame.width),
                padding: padding,
                maxWidthFraction: DesignTokens.panelMaxWidthFraction)
        }

        // tiles wrap into rows instead of scrolling horizontally (the AltTab
        // layout model); tiles never shrink. Only an extreme window count
        // exceeds the height budget and falls back to vertical scrolling.
        // A search keeps the grid of the whole list, so the panel stays as it is while
        // the person types and only the tiles change (#208).
        let listedCount = search?.listedCount ?? tileCount
        let capacity = SwitcherGridCapacity.columns(
            visibleWidth: visibleFrame.width,
            tileWidth: tileSize.width,
            spacing: metrics.columnSpacing,
            padding: padding,
            maxWidthFraction: DesignTokens.panelMaxWidthFraction,
            tileCount: listedCount)
        // a mirrored group imposes the most constrained display's grid on every
        // panel, so the same layout is guaranteed to fit on all of them
        // List is one column, so Up and Down step through the rows (#147)
        let columns = mode.usesListLayout ? 1 : max(1, min(capacity, sharedColumnLimit ?? capacity))
        columnsPerRow = columns
        let rowCapacity = SwitcherGridCapacity.maxVisibleRows(
            visibleHeight: visibleFrame.height,
            tileHeight: tileSize.height,
            rowSpacing: metrics.rowSpacing,
            padding: padding,
            maxHeightFraction: DesignTokens.panelMaxHeightFraction)
        func geometry(tileCount: Int) -> SwitcherPanelGeometry {
            SwitcherPanelGeometry(
                tileSize: tileSize,
                tileCount: tileCount,
                columns: columns,
                maxVisibleRows: max(1, min(rowCapacity, sharedRowLimit ?? rowCapacity)),
                padding: padding,
                spacing: metrics.columnSpacing,
                rowSpacing: metrics.rowSpacing)
        }
        let whole = geometry(tileCount: listedCount)
        let shown = search == nil ? whole : geometry(tileCount: tileCount)
        var content = CGSize(width: whole.gridSize.width, height: whole.visibleGridHeight)
        if search != nil {
            content.width = max(content.width, DesignTokens.searchMinimumContentWidth)
            content.height = max(content.height, DesignTokens.searchMinimumContentHeight)
        }
        let gridHeight = max(content.height, shown.gridSize.height)

        // The Close control overflows the first tiles' leading and top edges;
        // the document grows by that overflow so it is not clipped by the
        // scroll view. Below 14 pt of padding the part of its hit target
        // beyond the panel edge is clipped by the panel. The visible circle
        // stays inside the panel's frame at every padding; at the smallest
        // ones its outer edge meets the rounded corner (#142).
        // A List row holds its Close inside the row, so it has no overflow.
        let leadingOverflow = metrics.closeOverflow.leading
        let topOverflow = metrics.closeOverflow.top
        let documentWidth = content.width + leadingOverflow
        let documentHeight = gridHeight + topOverflow
        tilesContainer.frame = NSRect(
            x: 0, y: 0,
            width: documentWidth, height: documentHeight)
        // the found windows are centred like any partial row, from the first row down
        let tileOffset = CGVector(
            dx: leadingOverflow + ((content.width - shown.gridSize.width) / 2).rounded(.down),
            dy: gridHeight - shown.gridSize.height)
        for (tile, frame) in zip(tilePool.prefix(tileCount), shown.tileFrames) {
            tile.frame = frame.offsetBy(dx: tileOffset.dx, dy: tileOffset.dy)
        }

        scrollView.frame = NSRect(
            x: padding - leadingOverflow, y: padding,
            width: documentWidth,
            height: content.height + topOverflow)
        noMatchView.frame = NSRect(origin: CGPoint(x: padding, y: padding), size: content)
        // start reading from the first row (top of the grid)
        tilesContainer.scroll(
            NSPoint(
                x: 0,
                y: max(0, gridHeight - content.height)))

        let panelSize = CGSize(
            width: content.width + padding * 2, height: content.height + padding * 2 + searchBlockHeight)
        panelBackgroundView.frame = NSRect(origin: .zero, size: panelSize)

        // Keep most of the complete hit target inside the panel with only the
        // named overlap outside. The transparent host preserves that overflow;
        // the panel background and preview layout retain their exact size.
        // Below the padding the controls were drawn for, they move outward by
        // the difference, so a smaller padding never lets them cover more of
        // the last tile (#142).
        let controlSize = DesignTokens.chromeButtonHitSize
        let shift = max(0, DesignTokens.chromeButtonDesignPadding - padding)
        let overflow = DesignTokens.chromeButtonOutsideOverlap + shift
        settingsButton.frame = NSRect(
            x: panelSize.width - controlSize + overflow,
            y: panelSize.height - controlSize + overflow,
            width: controlSize, height: controlSize)
        permissionButton.frame = NSRect(
            x: panelSize.width - controlSize * 2 + shift,
            y: panelSize.height - controlSize + shift,
            width: controlSize, height: controlSize)
        let hostSize = NSSize(
            width: panelSize.width + overflow,
            height: panelSize.height + overflow)
        layoutSearchField()
        setFrame(NSRect(origin: origin(of: panelSize, in: visibleFrame), size: hostSize), display: true)
    }

    /// What the search field adds to the panel's height; nothing without a search.
    private var searchBlockHeight: CGFloat {
        search == nil ? 0 : DesignTokens.searchFieldHeight + DesignTokens.searchFieldGap
    }

    /// The panel sits in the middle of the display. The search field grows it upward, so
    /// the tiles stay where they were, unless the display has no room above.
    private func origin(of panelSize: CGSize, in visibleFrame: NSRect) -> NSPoint {
        NSPoint(
            x: visibleFrame.midX - panelSize.width / 2,
            y: min(
                visibleFrame.midY - (panelSize.height - searchBlockHeight) / 2,
                visibleFrame.maxY - panelSize.height))
    }

    /// The field at the top of the panel, inside its padding and clear of the
    /// permission button.
    private func layoutSearchField() {
        guard search != nil else { return }
        let panelSize = panelBackgroundView.frame.size
        let isExpanded = expandedPreviewID != nil
        let inset = isExpanded ? DesignTokens.expandedPreviewPanelInset : CGFloat(preferences.panelPadding)
        let end = permissionButton.isHidden ? panelSize.width - inset : permissionButton.frame.minX
        let limit = mode.usesListLayout ? CGFloat.infinity : DesignTokens.searchFieldMaximumWidth
        let width = min(limit, end - inset)
        searchView.frame = NSRect(
            x: min((panelSize.width - width) / 2, end - width).rounded(.down),
            y: panelSize.height - inset - DesignTokens.searchFieldHeight,
            width: width, height: DesignTokens.searchFieldHeight)
    }

    private func layoutExpandedPreview() {
        guard let screen = layoutScreen else { return }
        let visibleFrame = screen.visibleFrame
        var panelSize = DesignTokens.expandedPreviewPanelSize(
            imageSize: expandedPreviewView.imageSize,
            visibleFrame: visibleFrame.size)
        panelSize.height += searchBlockHeight
        panelBackgroundView.frame = NSRect(origin: .zero, size: panelSize)
        chromeView.frame = panelBackgroundView.bounds
        expandedPreviewView.frame = panelBackgroundView.bounds.insetBy(
            dx: DesignTokens.expandedPreviewPanelInset,
            dy: DesignTokens.expandedPreviewPanelInset)
        expandedPreviewView.frame.size.height -= searchBlockHeight
        let controlSize = DesignTokens.chromeButtonHitSize
        let overflow = DesignTokens.chromeButtonOutsideOverlap
        settingsButton.frame = NSRect(
            x: panelSize.width - controlSize + overflow,
            y: panelSize.height - controlSize + overflow,
            width: controlSize, height: controlSize)
        permissionButton.isHidden = true
        let hostSize = NSSize(
            width: panelSize.width + overflow,
            height: panelSize.height + overflow)
        layoutSearchField()
        setFrame(NSRect(origin: origin(of: panelSize, in: visibleFrame), size: hostSize), display: true)
    }

    private func applySelection() {
        for (index, tile) in tilePool.prefix(visibleTileCount).enumerated() {
            tile.isSelected = index == selectedIndex
        }
        if selectedIndex >= 0, selectedIndex < visibleTileCount {
            tilePool[selectedIndex].scrollToVisible(tilePool[selectedIndex].bounds)
        }
    }

    /// Test hook: whether the tile at `index` currently shows a snapshot image
    /// (regression coverage for preview/window association).
    func tileShowsPreviewForTesting(at index: Int) -> Bool {
        index >= 0 && index < visibleTileCount && tilePool[index].showsPreviewImage
    }

    func tileFrameForTesting(at index: Int) -> NSRect? {
        index >= 0 && index < visibleTileCount ? tilePool[index].frame : nil
    }

    func tileForTesting(at index: Int) -> SwitcherTileView? {
        index >= 0 && index < visibleTileCount ? tilePool[index] : nil
    }

    func closeFrameForTesting(at index: Int) -> NSRect? {
        guard let tile = tileForTesting(at: index) else { return nil }
        return tile.convert(tile.closeFrameForTesting, to: hostView)
    }

    /// Explicit offscreen-render hook used by the documentation harness.
    /// Production close visibility remains hover-driven.
    var selectedIndexForTesting: Int { selectedIndex }

    public func prepareCloseForRendering(at index: Int?) {
        for tile in tilePool.prefix(visibleTileCount) {
            tile.prepareCloseControlForRendering(visible: false)
        }
        if let index {
            tileForTesting(at: index)?.prepareCloseControlForRendering(visible: true)
        }
    }

    var settingsButtonFrameForTesting: NSRect { settingsButton.frame }
    var settingsButtonIsVisibleForTesting: Bool {
        settingsButton.isEnabled && settingsButton.alphaValue > 0
    }
    var gridFrameForTesting: NSRect { scrollView.frame }
    /// The part of the tiles' document the scroll view shows (#147).
    var visibleDocumentRectForTesting: NSRect { scrollView.contentView.documentVisibleRect }
    var documentSizeForTesting: NSSize { tilesContainer.frame.size }
    /// The text and the count the panel shows, or nil without a search (#208).
    var searchForTesting: (text: String, count: String)? {
        searchView.isHidden ? nil : (searchView.textForTesting, searchView.countForTesting)
    }
    var searchFrameForTesting: NSRect { searchView.frame }
    var showsNoMatchForTesting: Bool { !noMatchView.isHidden }
    var permissionButtonFrameForTesting: NSRect { permissionButton.frame }
    var permissionButtonIsHiddenForTesting: Bool { permissionButton.isHidden }
    var panelBackgroundFrameForTesting: NSRect { panelBackgroundView.frame }

    func setPanelHoverForTesting(_ hovered: Bool) {
        hostView.setPointerInside(hovered)
        updateSettingsButtonVisibility(animated: false)
    }

    private func updateSettingsButtonVisibility(animated: Bool) {
        let visible = presentationMode == .persistent || hostView.isPointerInside
        settingsButton.isEnabled = visible
        settingsButton.setAccessibilityHidden(!visible)
        let target: CGFloat = visible ? 1 : 0
        guard settingsButton.alphaValue != target else { return }
        let shouldAnimate =
            animated
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard shouldAnimate else {
            settingsButton.alphaValue = target
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = DesignTokens.settingsVisibilityFadeDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            settingsButton.animator().alphaValue = target
        }
    }

    @objc private func settingsClicked() {
        onSettingsRequested?()
    }

    @objc private func permissionClicked() {
        onPreviewPermissionRequested?()
    }
}
