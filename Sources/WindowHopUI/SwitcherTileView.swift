import AppKit
import WindowHopKit
import WindowHopSupport

/// A complete visible circle inside a larger pointer target. Drawing the badge
/// explicitly avoids SF Symbol optical bounds being cropped at the canvas edge.
private final class OverlayCloseButton: NSButton {
    /// A tile's circle and glyph; a List row draws a smaller one (#147).
    var visibleSize = DesignTokens.closeButtonVisibleSize { didSet { needsDisplay = true } }
    var glyphSize = DesignTokens.closeButtonGlyphSize { didSet { needsDisplay = true } }
    /// A destructive control turns red under the pointer (interface standard,
    /// rule 1; Apple HIG, Buttons: a destructive button uses system red).
    var isPointerInside = false { didSet { if isPointerInside != oldValue { needsDisplay = true } } }
    var circleColor: NSColor {
        isPointerInside ? DesignTokens.overlayDestructiveCircleColor : DesignTokens.overlayCircleColor
    }
    private var pointerArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let pointerArea { removeTrackingArea(pointerArea) }
        let area = NSTrackingArea(
            rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        pointerArea = area
    }

    override func mouseEntered(with event: NSEvent) { isPointerInside = true }
    override func mouseExited(with event: NSEvent) { isPointerInside = false }

    override func draw(_ dirtyRect: NSRect) {
        let visible = visibleSize
        let circleRect = NSRect(
            x: bounds.midX - visible / 2,
            y: bounds.midY - visible / 2,
            width: visible, height: visible)
        circleColor.setFill()
        NSBezierPath(ovalIn: circleRect).fill()
        let configuration = NSImage.SymbolConfiguration(
            pointSize: glyphSize,
            weight: .semibold
        )
        .applying(.init(paletteColors: [DesignTokens.overlayGlyphColor]))
        guard
            let glyph = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?
                .withSymbolConfiguration(configuration)
        else { return }
        let glyphSize = glyph.size
        glyph.draw(
            at: NSPoint(
                x: bounds.midX - glyphSize.width / 2,
                y: bounds.midY - glyphSize.height / 2),
            from: .zero, operation: .sourceOver, fraction: 1)
    }
}

/// A native, dependency-free placeholder that reads as a simplified macOS
/// window. Loading pulses gently; unavailable and permission-blocked states
/// use the same geometry without animation or card-level error copy.
private final class PreviewSkeletonView: NSView {
    enum Variant: Equatable {
        case loading
        case unavailable
    }

    var variant: Variant = .loading {
        didSet {
            needsDisplay = true
            refreshAnimation()
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            DesignTokens.previewSkeletonChromeFill.setFill()
            NSRect(
                x: bounds.minX,
                y: bounds.maxY - DesignTokens.previewSkeletonTitleBarHeight,
                width: bounds.width,
                height: DesignTokens.previewSkeletonTitleBarHeight
            ).fill()

            DesignTokens.previewSkeletonDotFill.setFill()
            let dot = DesignTokens.previewSkeletonDotSize
            for index in 0..<3 {
                let x =
                    DesignTokens.previewSkeletonInset
                    + CGFloat(index) * (dot + DesignTokens.previewSkeletonDotSpacing)
                let y = bounds.maxY - DesignTokens.previewSkeletonTitleBarHeight / 2 - dot / 2
                NSBezierPath(ovalIn: NSRect(x: x, y: y, width: dot, height: dot)).fill()
            }

            let fractions: [CGFloat]
            switch variant {
            case .loading:
                DesignTokens.previewSkeletonLineFill.setFill()
                fractions = DesignTokens.previewSkeletonLoadingLineFractions
            case .unavailable:
                DesignTokens.previewSkeletonUnavailableLineFill.setFill()
                fractions = DesignTokens.previewSkeletonUnavailableLineFractions
            }
            let availableWidth = bounds.width - DesignTokens.previewSkeletonInset * 2
            var y =
                bounds.maxY - DesignTokens.previewSkeletonTitleBarHeight
                - DesignTokens.previewSkeletonInset - DesignTokens.previewSkeletonLineHeight
            for fraction in fractions where y >= DesignTokens.previewSkeletonInset {
                let line = NSRect(
                    x: DesignTokens.previewSkeletonInset,
                    y: y,
                    width: availableWidth * fraction,
                    height: DesignTokens.previewSkeletonLineHeight)
                NSBezierPath(
                    roundedRect: line,
                    xRadius: DesignTokens.previewSkeletonLineRadius,
                    yRadius: DesignTokens.previewSkeletonLineRadius
                ).fill()
                y -=
                    DesignTokens.previewSkeletonLineHeight
                    + DesignTokens.previewSkeletonLineSpacing
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshAnimation()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    // The pulse lives only while the skeleton can be seen. Measured (#88): an
    // infinite pulse on a hidden layer inside a visible panel keeps
    // WindowServer compositing (~35% CPU against ~3% static), whereas an
    // ordered-out panel costs nothing.
    override func viewDidHide() {
        super.viewDidHide()
        stopAnimation()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        refreshAnimation()
    }

    func refreshAnimation() {
        layer?.removeAnimation(forKey: "previewSkeletonPulse")
        layer?.opacity = 1
        guard variant == .loading,
            window != nil,
            !isHiddenOrHasHiddenAncestor,
            !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        else { return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = DesignTokens.previewSkeletonMinimumOpacity
        pulse.toValue = 1
        pulse.duration = DesignTokens.previewSkeletonPulseDuration
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer?.add(pulse, forKey: "previewSkeletonPulse")
    }

    func stopAnimation() {
        layer?.removeAnimation(forKey: "previewSkeletonPulse")
        layer?.opacity = 1
    }

    var isAnimatingForTesting: Bool {
        layer?.animation(forKey: "previewSkeletonPulse") != nil
    }
}

/// One switcher entry in any appearance (List rows are described at
/// `layoutListRow`):
/// - App Icons: a genuinely large application icon dominates the tile.
/// - Window Previews: a window snapshot covering its canvas, with the app icon as a
///   corner badge; until (or unless) a preview arrives, a quiet fixed-size
///   skeleton remains behind that same corner-aligned badge.
/// Titles and optional metadata use one shared native typography hierarchy.
/// Hovering reveals an overlay close control that
/// routes through the same confirmation flow as Delete.
package final class SwitcherTileView: NSView {
    var onClick: (() -> Void)?
    var onCloseRequest: (() -> Void)?

    /// The window this tile presents and what it last rendered for it; nil
    /// when the tile is released or was never configured, so its next use
    /// always configures it.
    private(set) var shown: (id: AnyHashable, content: Content)?

    private var metrics = Metrics.appIcons(showTabCounts: false)
    private var mode = AppearanceMode.appIcons
    private var previewState = PreviewPresentationState.loading
    private var showTabCounts = false
    private var previewScaling = Preferences.Defaults.previewScaling
    private var badgeStyle = PreviewBadgeStyle()
    private var hasPreview: Bool { previewState == .loaded }

    private let selectionBackgroundView = NSView()
    private let iconView = NSImageView()
    private let previewView = NSImageView()
    /// The canvas's rounded shape: it clips the snapshot, which covers it
    /// (#127). The snapshot itself has square corners.
    private let previewClipView = NSView()
    /// Carries the snapshot's soft shadow: the shadow path follows the
    /// preview's rounded shape, so no rectangular halo can appear (the clip on
    /// previewView would swallow a shadow set on it directly).
    private let previewShadowView = NSView()
    /// Semantic canvas surface behind loaded, letterboxed, loading, blocked,
    /// and unavailable content. It is always the same fixed geometry.
    private let previewSurfaceView = NSView()
    private let skeletonView = PreviewSkeletonView()
    private let badgeIconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let tabsLabel = NSTextField(labelWithString: "")
    private let closeButton = OverlayCloseButton()
    private var isClosable = true
    private let keycapView = TileKeycapView()
    private var trackingArea: NSTrackingArea?
    private var suppressHoverForRendering = false

    var isSelected = false {
        // every refresh sets the selection on every tile: restyling only on a
        // real change keeps a 100+ tile refresh from relaying out all of them
        didSet { if isSelected != oldValue { applySelectionStyle() } }
    }

    private var isHovered = false {
        didSet { if isHovered != oldValue { applySelectionStyle() } }
    }

    /// Whether the tile currently shows a window snapshot (test hook for the
    /// stale-state regression coverage; pooled tiles must never carry a
    /// previous window's image).
    var showsPreviewImage: Bool { hasPreview && !previewView.isHidden && previewView.image != nil }
    var previewCanvasFrameForTesting: NSRect { previewSurfaceView.frame }
    /// The snapshot's frame in the tile, before the canvas clips it.
    var previewImageFrameForTesting: NSRect {
        previewView.frame.offsetBy(dx: previewClipView.frame.minX, dy: previewClipView.frame.minY)
    }
    var previewClipFrameForTesting: NSRect { previewClipView.frame }
    var badgeFrameForTesting: NSRect { badgeIconView.frame }
    var closeFrameForTesting: NSRect { closeButton.frame }
    var closeControlForTesting: NSButton { closeButton }
    var iconFrameForTesting: NSRect { iconView.frame }
    var keycapFrameForTesting: NSRect? { keycapView.isHidden ? nil : keycapView.frame }
    var previewSurfaceColorForTesting: NSColor? {
        guard let color = previewSurfaceView.layer?.backgroundColor else { return nil }
        return NSColor(cgColor: color)
    }
    var selectionBackgroundColorForTesting: NSColor? {
        guard let color = selectionBackgroundView.layer?.backgroundColor else { return nil }
        return NSColor(cgColor: color)
    }
    var selectionBackgroundFrameForTesting: NSRect { selectionBackgroundView.frame }
    var selectionBackgroundAlphaForTesting: CGFloat {
        selectionBackgroundView.layer?.backgroundColor?.alpha ?? 0
    }
    var showsUnavailableStateForTesting: Bool {
        previewState == .captureUnavailable && !skeletonView.isHidden
    }
    var showsLoadingStateForTesting: Bool {
        previewState == .loading && !skeletonView.isHidden
    }
    var showsPermissionUnavailableStateForTesting: Bool {
        previewState == .permissionUnavailable && !skeletonView.isHidden
    }
    var skeletonIsAnimatingForTesting: Bool { skeletonView.isAnimatingForTesting }
    var metadataIsHiddenForTesting: Bool { tabsLabel.isHidden }
    var titleFrameForTesting: NSRect { titleLabel.frame }
    var metadataFrameForTesting: NSRect { tabsLabel.frame }
    var metadataCellWidthForTesting: CGFloat { tabsLabel.cell?.cellSize.width ?? 0 }
    func setCloseHoverForTesting(_ inside: Bool) { closeButton.isPointerInside = inside }
    var closeCircleColorForTesting: NSColor { closeButton.circleColor }
    var titleBaselineForTesting: CGFloat { titleLabel.frame.maxY - titleLabel.firstBaselineOffsetFromTop }
    var metadataBaselineForTesting: CGFloat { tabsLabel.frame.maxY - tabsLabel.firstBaselineOffsetFromTop }
    var titleFontForTesting: NSFont? { titleLabel.font }
    var metadataFontForTesting: NSFont? { tabsLabel.font }

    /// Tiles are pooled and reconfigured (never recreated per session) so the
    /// panel opens fast even with 100+ windows.
    init() {
        super.init(
            frame: NSRect(
                origin: .zero,
                size: Metrics.appIcons(showTabCounts: false).tileSize))

        selectionBackgroundView.wantsLayer = true
        selectionBackgroundView.layer?.cornerRadius = DesignTokens.iconSelectionCornerRadius
        selectionBackgroundView.layer?.cornerCurve = .continuous
        addSubview(selectionBackgroundView)

        previewSurfaceView.wantsLayer = true
        previewSurfaceView.layer?.cornerRadius = DesignTokens.previewCornerRadius
        previewSurfaceView.layer?.cornerCurve = .continuous
        addSubview(previewSurfaceView)

        previewShadowView.wantsLayer = true
        previewShadowView.layer?.shadowColor = NSColor.black.cgColor
        previewShadowView.layer?.shadowOpacity = DesignTokens.previewShadowOpacity
        previewShadowView.layer?.shadowRadius = DesignTokens.previewShadowRadius
        previewShadowView.layer?.shadowOffset = DesignTokens.previewShadowOffset
        addSubview(previewShadowView)

        previewClipView.wantsLayer = true
        previewClipView.layer?.cornerRadius = DesignTokens.previewCornerRadius
        previewClipView.layer?.cornerCurve = .continuous
        previewClipView.layer?.masksToBounds = true
        addSubview(previewClipView)

        previewView.imageScaling = .scaleProportionallyUpOrDown
        previewView.wantsLayer = true
        previewClipView.addSubview(previewView)

        addSubview(skeletonView)

        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.wantsLayer = true
        addSubview(iconView)

        badgeIconView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(badgeIconView)

        titleLabel.font = DesignTokens.titleFont
        titleLabel.textColor = .labelColor
        titleLabel.alignment = .center
        // wrap to two lines, then truncate — never an ellipsis a line early.
        // word-wrap + truncatesLastVisibleLine is the frame-based recipe;
        // .byTruncatingTail alone keeps the field single-line
        titleLabel.usesSingleLineMode = false
        titleLabel.lineBreakMode = .byWordWrapping
        titleLabel.cell?.wraps = true
        titleLabel.cell?.isScrollable = false
        titleLabel.cell?.truncatesLastVisibleLine = true
        titleLabel.maximumNumberOfLines = DesignTokens.titleMaxLines
        titleLabel.allowsDefaultTighteningForTruncation = false
        addSubview(titleLabel)

        tabsLabel.font = DesignTokens.metadataFont
        tabsLabel.textColor = .secondaryLabelColor
        tabsLabel.alignment = .center
        tabsLabel.lineBreakMode = .byTruncatingTail
        addSubview(tabsLabel)

        closeButton.isBordered = false
        closeButton.bezelStyle = .regularSquare
        closeButton.target = self
        closeButton.action = #selector(closeClicked)
        closeButton.toolTip = String(localized: "Close Window")
        // drawn by hand with no title or image, the control reads as AXUnknown
        // unless it states its role; hidden, AppKit still leaves it out of the tree
        closeButton.setAccessibilityElement(true)
        closeButton.setAccessibilityRole(.button)
        closeButton.isHidden = true
        addSubview(closeButton)
        keycapView.isHidden = true
        addSubview(keycapView)

        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        applyClosability()
        applySelectionStyle()
    }

    /// Essential actions stay keyboard-reachable (Delete); the custom action
    /// mirrors the hover control for VoiceOver users. The tabs list has neither.
    private func applyClosability() {
        guard isClosable else {
            closeButton.isHidden = true
            setAccessibilityCustomActions([])
            return
        }
        setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name: String(localized: "Close Window")) { [weak self] in
                self?.onCloseRequest?()
                return true
            }
        ])
    }

    /// What a screen reader says for `item`: the tile's label and the selection
    /// announcement share this one composition, so the spoken target always
    /// matches the tile.
    static func accessibilityText(for item: SwitcherItem, showTabCounts: Bool) -> String {
        var parts = [item.displayTitle, item.appName]
        let tabsText = tabsText(for: item)
        if showTabCounts, !tabsText.isEmpty { parts.append(tabsText) }
        return parts.joined(separator: ", ")
    }

    /// Names the window the way its tile does, so two same-app windows sharing a
    /// raw title stay distinguishable where the destructive action is confirmed.
    package static func closeConfirmationMessage(for item: SwitcherItem) -> String {
        String(
            localized: "Close “\(item.displayTitle)” in \(item.appName)?",
            comment: "Placeholders are the window title and the application name.")
    }

    /// What a screen reader says for the hover Close control of `item`.
    static func closeAccessibilityLabel(for item: SwitcherItem) -> String {
        String(
            localized: "Close \(item.displayTitle)",
            comment: "Spoken label of a tile's Close control. The placeholder is the window title.")
    }

    /// How to reach `item` by its letter (#139), or nil when it has none. The
    /// tile's hint and the selection announcement both speak it, because the
    /// announcement is all VoiceOver hears while the switcher is open.
    static func shortcutHint(for item: SwitcherItem) -> String? {
        item.shortcut.map { shortcut in
            if item.tab != nil {
                return String(
                    localized: "Press \(shortcut.label) to switch to this tab",
                    comment: "The placeholder is the letter key shown on the tab's row.")
            }
            return String(
                localized: "Press \(shortcut.label) to switch to this window",
                comment: "The placeholder is the letter key shown on the tile.")
        }
    }

    private static func tabsText(for item: SwitcherItem) -> String {
        // String(count) keeps the digits unformatted, as before the catalog: an integer
        // interpolated into String(localized:) follows the locale's digit grouping
        item.tabCount.map { count in
            String(localized: "\(String(count)) tabs", comment: "The placeholder is a tab count.")
        } ?? ""
    }

    func configure(
        item: SwitcherItem,
        mode: AppearanceMode,
        showTabCounts: Bool,
        canvasWidth: CGFloat,
        iconSize: CGFloat = CGFloat(Preferences.Defaults.iconSize),
        titleTruncation: TitleTruncation = Preferences.Defaults.titleTruncation,
        previewScaling: PreviewScaling = Preferences.Defaults.previewScaling,
        badgeStyle: PreviewBadgeStyle = PreviewBadgeStyle(),
        preview: NSImage?,
        presentation: PreviewPresentationState = .loading
    ) {
        shown = (
            item.id,
            Content(
                item: item, mode: mode, showTabCounts: showTabCounts, canvasWidth: canvasWidth,
                iconSize: iconSize, titleTruncation: titleTruncation, previewScaling: previewScaling,
                badgeStyle: badgeStyle)
        )
        self.mode = mode
        self.showTabCounts = showTabCounts
        self.previewScaling = previewScaling
        self.badgeStyle = badgeStyle
        if isClosable != item.isClosable {
            isClosable = item.isClosable
            applyClosability()
        }
        let list = mode.usesListLayout
        closeButton.visibleSize = list ? DesignTokens.listCloseVisibleSize : DesignTokens.closeButtonVisibleSize
        closeButton.glyphSize = list ? DesignTokens.listCloseGlyphSize : DesignTokens.closeButtonGlyphSize
        metrics = Metrics.metrics(
            for: mode, showTabCounts: showTabCounts, canvasWidth: canvasWidth, iconSize: iconSize)
        let tabsText = Self.tabsText(for: item)
        iconView.image = item.icon
        badgeIconView.image = item.icon
        setTypography(title: item.displayTitle, truncation: titleTruncation, metadata: tabsText)
        tabsLabel.isHidden = !showTabCounts
        setAccessibilityLabel(Self.accessibilityText(for: item, showTabCounts: showTabCounts))
        // the hover control is its own AXButton: it names the window it closes,
        // so VoiceOver never hears a bare "Close Window" among several tiles
        closeButton.setAccessibilityLabel(Self.closeAccessibilityLabel(for: item))
        // the hint, not the label: the selection announcement shares the label
        keycapView.label = item.shortcut?.label
        setAccessibilityHelp(Self.shortcutHint(for: item))
        needsLayout = true
        // a pooled tile may be re-representing another window: any in-flight
        // crossfade belongs to the previous occupant, never the next one
        previewView.layer?.removeAllAnimations()
        previewState = .loading
        setPreview(preview)
        // acquisition state belongs to the window, not the pooled slot: the
        // panel passes what it recorded for this id
        setPreviewPresentation(presentation)
        applySelectionStyle()
    }

    /// Applies (or clears) the window preview. While a window has no snapshot
    /// the tile shows a quiet loading skeleton under the corner badge, and the first
    /// capture fades in over it. When a fresh capture replaces a cached
    /// snapshot mid-session it crossfades in place — same geometry, no blank
    /// frame, no layout shift. Reduce Motion disables both animations.
    func setPreview(_ image: NSImage?, fadeIn: Bool = false) {
        let hadPreview = hasPreview
        previewState = mode == .windowPreviews && image != nil ? .loaded : .loading
        updateSkeletonPresentation()
        let animatable =
            fadeIn && hasPreview && window != nil && !isHidden
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if animatable, hadPreview {
            // cached → fresh: crossfade the layer contents in place
            let crossfade = CATransition()
            crossfade.duration = DesignTokens.previewRefreshFadeDuration
            crossfade.type = .fade
            previewView.layer?.add(crossfade, forKey: "previewRefresh")
            previewView.image = image
            previewView.alphaValue = 1
        } else {
            previewView.image = hasPreview ? image : nil
            if animatable {
                // placeholder → first capture: fade in over the card
                previewView.alphaValue = 0
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = DesignTokens.previewFillInFadeDuration
                    previewView.animator().alphaValue = 1
                }
            } else {
                previewView.alphaValue = 1
            }
        }
        previewView.isHidden = !hasPreview
        badgeIconView.isHidden = mode != .windowPreviews
        needsLayout = true
    }

    /// Shows a loading, capture-unavailable, or permission-blocked skeleton
    /// without disturbing a cached or loaded preview. The fixed canvas, badge,
    /// title, and outline never move. `.loaded` only arrives with an image
    /// through `setPreview`, so it is ignored here.
    func setPreviewPresentation(_ presentation: PreviewPresentationState) {
        guard mode == .windowPreviews, !hasPreview, presentation != .loaded else { return }
        previewState = presentation
        updateSkeletonPresentation()
        needsLayout = true
    }

    /// Drops the snapshot this tile holds once it no longer presents it (a
    /// hidden pool slot, or every tile after a session ends), so the provider
    /// cache stays the only warm owner. Deliberately not `setPreview(nil)`:
    /// that path switches to the loading variant and would start a pulse on
    /// a tile nobody sees. The next `configure` restores everything.
    func releasePreviewContent() {
        shown = nil
        previewView.layer?.removeAllAnimations()
        previewView.image = nil
        skeletonView.stopAnimation()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The app badge on the Window Previews canvas: the setting's size scaled
    /// to the canvas width, placed by the rule the expanded preview shares (#141).
    private func badgeFrame(canvas: NSRect) -> NSRect {
        PreviewBadgeLayout.frame(
            canvas: canvas, placement: badgeStyle.placement,
            side: PreviewBadgeLayout.tileSide(size: badgeStyle.size, canvasWidth: canvas.width),
            cornerOverlap: DesignTokens.previewOverlayOverlap)
    }

    override package func layout() {
        super.layout()
        if mode.usesListLayout {
            layoutListRow()
            return
        }
        let size = metrics.tileSize
        let contentHeight = metrics.contentHeight
        let contentBox = NSRect(
            x: DesignTokens.tileLabelInset,
            y: size.height - DesignTokens.contentTopInset - contentHeight,
            width: size.width - DesignTokens.tileLabelInset * 2,
            height: contentHeight)
        let selectionPadding =
            mode == .appIcons
            ? DesignTokens.iconSelectionPadding
            : DesignTokens.previewSelectionPadding
        selectionBackgroundView.frame = contentBox.insetBy(
            dx: -selectionPadding, dy: -selectionPadding)
        selectionBackgroundView.layer?.cornerRadius =
            mode == .appIcons
            ? DesignTokens.iconSelectionCornerRadius
            : DesignTokens.previewCornerRadius + selectionPadding
        if hasPreview {
            // Fill covers the fixed canvas and its rounded clip trims the
            // overflow (#127); Fit shows the whole window with the preview
            // surface in the bands (#146). The overlays keep the canvas.
            previewClipView.frame = contentBox
            previewView.frame = PreviewCaptureSizing.tileRect(
                imageSize: previewView.image?.size,
                in: NSRect(origin: .zero, size: contentBox.size),
                scaling: previewScaling)
            previewShadowView.frame = contentBox
            previewShadowView.layer?.shadowPath = CGPath(
                roundedRect: CGRect(origin: .zero, size: contentBox.size),
                cornerWidth: DesignTokens.previewCornerRadius,
                cornerHeight: DesignTokens.previewCornerRadius, transform: nil)
            // Both overlays belong to the fixed display-aspect canvas, never
            // the source image's fitted bounds.
            badgeIconView.frame = badgeFrame(canvas: contentBox)
        } else if mode == .windowPreviews {
            // placeholder card keeps the geometry stable until a snapshot fades in
            previewSurfaceView.frame = contentBox
            badgeIconView.frame = badgeFrame(canvas: contentBox)
        } else {
            let iconSize = metrics.iconSize
            iconView.frame = NSRect(
                x: contentBox.midX - iconSize / 2,
                y: contentBox.midY - iconSize / 2,
                width: iconSize, height: iconSize)
        }
        iconView.isHidden = mode == .windowPreviews
        previewSurfaceView.frame = contentBox
        previewSurfaceView.isHidden = mode == .appIcons
        skeletonView.frame = contentBox
        skeletonView.isHidden = mode != .windowPreviews || hasPreview
        previewShadowView.isHidden = mode == .appIcons
        previewShadowView.frame = contentBox
        previewShadowView.layer?.shadowPath = CGPath(
            roundedRect: CGRect(origin: .zero, size: contentBox.size),
            cornerWidth: DesignTokens.previewCornerRadius,
            cornerHeight: DesignTokens.previewCornerRadius, transform: nil)
        let labelWidth = titleWidth
        // the zone is two lines tall; a single-line title centers within it so
        // one- and two-line cards read as the same layout
        let zone = NSRect(
            x: titleInset,
            y: DesignTokens.titleY(showMetadata: showTabCounts),
            width: labelWidth, height: DesignTokens.titleZoneHeight)
        let textHeight = min(
            titleLabel.cell?.cellSize(forBounds: zone).height
                ?? DesignTokens.titleZoneHeight,
            DesignTokens.titleZoneHeight)
        titleLabel.frame = NSRect(
            x: zone.minX,
            y: zone.minY + ((zone.height - textHeight) / 2).rounded(.down),
            width: labelWidth, height: textHeight)
        tabsLabel.frame = NSRect(
            x: titleInset,
            y: DesignTokens.labelBottomInset,
            width: labelWidth,
            height: DesignTokens.metadataHeight)
        // Unlike the app badge, Close is centered exactly on the fixed
        // canvas's top-left point. Its overlay frame never participates in
        // measurement and intentionally extends beyond the canvas.
        let button = DesignTokens.closeButtonHitSize
        closeButton.frame = NSRect(
            x: contentBox.minX - button / 2,
            y: contentBox.maxY - button / 2,
            width: button, height: button)
        // outside the title zone, so a letter never changes the title's width
        let keycap = keycapView.fittingSize
        // never past the tile's edge, where the last column's clip would cut it
        let shift =
            mode == .appIcons
            ? min(
                DesignTokens.tileKeycapOutwardShift(iconSize: metrics.iconSize, keycapWidth: keycap.width),
                DesignTokens.tileLabelInset + DesignTokens.tileKeycapCanvasInset) : 0
        keycapView.frame = NSRect(
            x: contentBox.maxX - DesignTokens.tileKeycapCanvasInset + shift - keycap.width,
            y: contentBox.maxY - DesignTokens.tileKeycapCanvasInset - keycap.height,
            width: keycap.width, height: keycap.height)
    }

    /// One List row (#147), laid out from `bounds`, because the panel may cap
    /// the width: the selection plate across the row, the icon at the leading
    /// inset, the title on one line, the tab count before the trailing keycap
    /// slot, and Close covering the icon on hover.
    private func layoutListRow() {
        let height = bounds.height
        let inset = DesignTokens.listRowHorizontalInset
        selectionBackgroundView.frame = bounds.insetBy(dx: 0, dy: DesignTokens.listSelectionVerticalInset)
        selectionBackgroundView.layer?.cornerRadius = DesignTokens.listSelectionCornerRadius
        let icon = DesignTokens.listIconSize
        iconView.frame = NSRect(x: inset, y: ((height - icon) / 2).rounded(.down), width: icon, height: icon)
        // Close takes the icon's place while it shows, as on a Safari tab
        iconView.isHidden = !closeButton.isHidden
        previewSurfaceView.isHidden = true
        previewShadowView.isHidden = true
        skeletonView.isHidden = true
        badgeIconView.isHidden = true
        previewView.isHidden = true

        let slot = NSRect(
            x: bounds.width - inset - DesignTokens.listKeycapSlotWidth, y: 0,
            width: DesignTokens.listKeycapSlotWidth, height: height)
        let keycap = keycapView.fittingSize
        keycapView.frame = NSRect(
            x: slot.maxX - keycap.width, y: ((height - keycap.height) / 2).rounded(.down),
            width: keycap.width, height: keycap.height)

        var titleEnd = slot.minX - DesignTokens.listTitleAccessoryGap
        let titleHeight = ceil(titleLabel.cell?.cellSize.height ?? titleLabel.attributedStringValue.size().height)
        let titleY = ((height - titleHeight) / 2).rounded(.down)
        if !tabsLabel.isHidden, !tabsLabel.stringValue.isEmpty {
            // the cell's own size includes its text inset, so nothing is cut
            let tabsSize = tabsLabel.cell?.cellSize ?? tabsLabel.attributedStringValue.size()
            let tabs = ceil(tabsSize.width)
            // the count sits on the title's baseline, not centred by its box
            let tabsHeight = ceil(tabsSize.height)
            let titleBaseline = titleY + titleHeight - titleLabel.firstBaselineOffsetFromTop
            tabsLabel.frame = NSRect(
                x: titleEnd - tabs, y: titleBaseline - (tabsHeight - tabsLabel.firstBaselineOffsetFromTop),
                width: tabs, height: tabsHeight)
            titleEnd = tabsLabel.frame.minX - DesignTokens.listTitleAccessoryGap
        } else {
            tabsLabel.frame = .zero
        }
        let titleX = inset + icon + DesignTokens.listIconTitleGap
        titleLabel.frame = NSRect(
            x: titleX, y: titleY,
            width: max(0, titleEnd - titleX), height: titleHeight)
        // a cut title shows in full on hover, as on a tile (#180)
        toolTip = titleLabel.attributedStringValue.size().width > titleLabel.frame.width ? titleLabel.stringValue : nil

        let close = DesignTokens.listCloseHitSize
        closeButton.frame = NSRect(
            x: iconView.frame.midX - close / 2, y: iconView.frame.midY - close / 2,
            width: close, height: close)
    }

    private func applySelectionStyle() {
        // Both appearances use one background plate for selection; previews
        // never stack a neutral border and a focus ring.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let emphasized = isHovered
            let fill: NSColor
            if mode.usesListLayout {
                // a hovered row shows its Close; a second grey bar beside the
                // selection would blur which row opens on release
                fill = isSelected ? DesignTokens.iconSelectionFill : .clear
            } else if mode == .appIcons {
                fill =
                    isSelected
                    ? DesignTokens.iconSelectionFill
                    : (emphasized ? DesignTokens.iconEmphasisFill : .clear)
            } else {
                fill =
                    isSelected
                    ? DesignTokens.previewSelectionFill
                    : (emphasized ? DesignTokens.previewEmphasisFill : .clear)
            }
            selectionBackgroundView.layer?.backgroundColor = fill.cgColor
            previewSurfaceView.layer?.backgroundColor = DesignTokens.previewSurfaceFill.cgColor
        }
        needsLayout = true
    }

    private func updateSkeletonPresentation() {
        // hide before the variant restarts the pulse, so App Icons tiles and
        // loaded previews never animate an invisible skeleton until layout
        skeletonView.isHidden = mode != .windowPreviews || hasPreview
        switch previewState {
        case .loading:
            skeletonView.variant = .loading
        case .permissionUnavailable, .captureUnavailable:
            skeletonView.variant = .unavailable
        case .loaded:
            skeletonView.stopAnimation()
        }
    }

    /// The width of the title zone, shared by `layout` and the measurement
    /// that shortens a title in the middle or at the start (#144).
    private var titleInset: CGFloat { DesignTokens.titleInset(tileWidth: metrics.tileSize.width) }
    private var titleWidth: CGFloat { metrics.tileSize.width - titleInset * 2 }

    private static let titleAttributes: [NSAttributedString.Key: Any] = {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        return [
            .font: DesignTokens.titleFont,
            .foregroundColor: NSColor.labelColor,
            .kern: DesignTokens.titleLetterSpacing,
            .paragraphStyle: paragraph,
        ]
    }()

    /// Measures a candidate title with the label's attributes and wrapping,
    /// with no line limit, so a title that needs a third line does not fit.
    private static let measuringCell: NSTextFieldCell = {
        let cell = NSTextFieldCell(textCell: "")
        cell.wraps = true
        cell.isScrollable = false
        cell.lineBreakMode = .byWordWrapping
        return cell
    }()

    /// `title` as the tile shows it: at End, AppKit cuts the second line at its
    /// end as before; at Middle and Start, `TitleElision` shortens it to fit the
    /// two-line zone. In every mode a word wider than a line ends in the
    /// ellipsis instead of splitting across the lines (#180).
    static func visibleTitle(_ title: String, truncation: TitleTruncation, width: CGFloat) -> String {
        func height(_ text: String) -> CGFloat { titleHeight(text, width: width) }
        let oneLine = height("A")
        let fitsLine = { (text: String) in height(text) <= oneLine }
        // a word wider than the zone is cut, never split across the lines (#180)
        func cuttingOverlongWords(_ text: String) -> String {
            TitleElision.cuttingOverlongWords(
                text, fitsLine: fitsLine,
                lastBreak: { lastLineBreak(in: $0, within: $1) })
        }
        let shortened = TitleElision.fit(
            cuttingOverlongWords(title), truncation: truncation,
            fits: { height($0) <= DesignTokens.titleZoneHeight },
            fitsFirstLine: fitsLine)
        // a Middle or Start cut can join the ends of two words into one
        guard truncation == .end else { return cuttingOverlongWords(shortened) }
        return TitleElision.endingAtACutWord(shortened) { height($0) <= DesignTokens.titleZoneHeight }
    }

    /// The height `text` takes in the title's attributes and wrapping at
    /// `width`, with no line limit.
    private static func titleHeight(_ text: String, width: CGFloat) -> CGFloat {
        measuringCell.attributedStringValue = NSAttributedString(string: text, attributes: titleAttributes)
        return measuringCell.cellSize(
            forBounds: NSRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude)
        ).height
    }

    /// The text system's last line-break opportunity within the first `count`
    /// characters of `word`, in characters, or nil: the place word wrap would
    /// break the word on its own, such as after a `/`.
    private static func lastLineBreak(in word: String, within count: Int) -> Int? {
        let text = NSAttributedString(string: word, attributes: titleAttributes)
        let before = word.utf16.distance(
            from: word.startIndex, to: word.index(word.startIndex, offsetBy: count))
        let found = text.lineBreak(before: before, within: NSRange(location: 0, length: text.length))
        guard found != NSNotFound, found > 0, found <= before else { return nil }
        return word.distance(from: word.startIndex, to: String.Index(utf16Offset: found, in: word))
    }

    var titleHeightForTesting: CGFloat {
        titleLabel.cell?.cellSize(
            forBounds: NSRect(x: 0, y: 0, width: titleWidth, height: .greatestFiniteMagnitude)
        ).height ?? .infinity
    }

    var visibleTitleForTesting: String { titleLabel.stringValue }

    private func setTypography(title: String, truncation: TitleTruncation, metadata: String) {
        let list = mode.usesListLayout
        // a List row is one line that AppKit cuts, like the expanded preview;
        // a tile wraps to two lines and cuts the second (#147)
        titleLabel.usesSingleLineMode = list
        titleLabel.cell?.wraps = !list
        titleLabel.cell?.truncatesLastVisibleLine = !list
        titleLabel.maximumNumberOfLines = list ? 1 : DesignTokens.titleMaxLines
        if list {
            var attributes = Self.titleAttributes
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .left
            paragraph.lineBreakMode = ExpandedPreviewView.lineBreakMode(for: truncation)
            attributes[.paragraphStyle] = paragraph
            titleLabel.lineBreakMode = paragraph.lineBreakMode
            titleLabel.alignment = .left
            titleLabel.attributedStringValue = NSAttributedString(string: title, attributes: attributes)
            // the tooltip depends on the row width, so `layoutListRow` sets it
        } else {
            titleLabel.lineBreakMode = .byWordWrapping
            titleLabel.alignment = .center
            let visible = Self.visibleTitle(title, truncation: truncation, width: titleWidth)
            titleLabel.attributedStringValue = NSAttributedString(
                string: visible, attributes: Self.titleAttributes)
            // a cut title shows in full on hover, as VoiceOver already reads it
            let cut = visible != title || Self.titleHeight(title, width: titleWidth) > DesignTokens.titleZoneHeight
            toolTip = cut ? title : nil
        }

        let metadataParagraph = NSMutableParagraphStyle()
        metadataParagraph.alignment = list ? .right : .center
        metadataParagraph.lineBreakMode = .byTruncatingTail
        tabsLabel.attributedStringValue = NSAttributedString(
            string: metadata,
            attributes: [
                .font: DesignTokens.metadataFont,
                .foregroundColor: NSColor.secondaryLabelColor,
                .kern: DesignTokens.metadataLetterSpacing,
                .paragraphStyle: metadataParagraph,
            ])
    }

    func refreshMotionPreference() {
        skeletonView.refreshAnimation()
    }

    /// Selection color is CGColor-backed; refresh when the appearance flips.
    override package func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applySelectionStyle()
    }

    // MARK: - Hover close control (overlay: never shifts layout)

    override package func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override package func mouseEntered(with event: NSEvent) {
        guard !suppressHoverForRendering else { return }
        isHovered = true
        closeButton.isHidden = !isClosable
    }

    override package func mouseExited(with event: NSEvent) {
        isHovered = false
        closeButton.isHidden = true
        closeButton.isPointerInside = false
    }

    /// Pooled tiles can be hidden/reused while a stale hover state lingers.
    func resetHoverState() {
        isHovered = false
        closeButton.isHidden = true
        closeButton.isPointerInside = false
    }

    /// Offscreen render harness hook. Production visibility continues to be
    /// driven exclusively by pointer hover and the keyboard/VoiceOver action.
    func prepareCloseControlForRendering(visible: Bool) {
        suppressHoverForRendering = true
        isHovered = visible
        closeButton.isHidden = !visible
    }

    /// Allows the document view to preserve the complete overlay hit target
    /// even for the portion intentionally outside this tile's bounds.
    func closeControlHitTest(_ point: NSPoint) -> NSView? {
        guard !closeButton.isHidden, closeButton.frame.contains(point) else { return nil }
        return closeButton
    }

    @objc private func closeClicked() {
        onCloseRequest?()
    }

    /// The exposed AXButton role promises a standard Press action, so assistive
    /// technology must reach the same activation path as a pointer click.
    /// Apple: Implementing Accessibility for Custom Controls.
    override package func accessibilityPerformPress() -> Bool {
        guard let onClick else { return false }
        onClick()
        return true
    }

    override package func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override package func mouseDown(with event: NSEvent) {
        onClick?()
    }
}

/// The letter that selects a tile (#139), drawn as a small key cap in the
/// overlay colors Close uses, legible over any snapshot in Light and Dark. It
/// is decoration: the tile's accessibility help names the letter instead.
private final class TileKeycapView: NSView {
    private let textField = NSTextField(labelWithString: "")

    var label: String? {
        didSet {
            textField.stringValue = label ?? ""
            isHidden = label == nil
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = DesignTokens.tileKeycapCornerRadius
        layer?.cornerCurve = .continuous
        textField.font = .systemFont(
            ofSize: DesignTokens.tileKeycapFontSize, weight: DesignTokens.tileKeycapFontWeight)
        textField.alignment = .center
        textField.textColor = DesignTokens.overlayGlyphColor
        addSubview(textField)
        setAccessibilityElement(false)
        textField.setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var fittingSize: NSSize {
        let text = textField.intrinsicContentSize
        return NSSize(
            width: max(
                DesignTokens.tileKeycapMinWidth,
                ceil(text.width) + DesignTokens.tileKeycapHorizontalPadding * 2),
            height: DesignTokens.tileKeycapHeight)
    }

    override func layout() {
        super.layout()
        let height = textField.intrinsicContentSize.height
        textField.frame = NSRect(
            x: 0, y: ((bounds.height - height) / 2).rounded(.down),
            width: bounds.width, height: height)
    }

    override func updateLayer() {
        layer?.backgroundColor = DesignTokens.overlayCircleColor.cgColor
    }

    override var wantsUpdateLayer: Bool { true }
}
