import AppKit
import WindowHopKit

/// A complete visible circle inside a larger pointer target. Drawing the badge
/// explicitly avoids SF Symbol optical bounds being cropped at the canvas edge.
private final class OverlayCloseButton: NSButton {
    override func draw(_ dirtyRect: NSRect) {
        let visible = DesignTokens.closeButtonVisibleSize
        let circleRect = NSRect(
            x: bounds.midX - visible / 2,
            y: bounds.midY - visible / 2,
            width: visible, height: visible)
        DesignTokens.overlayCircleColor.setFill()
        NSBezierPath(ovalIn: circleRect).fill()
        let configuration = NSImage.SymbolConfiguration(
            pointSize: DesignTokens.closeButtonGlyphSize,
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

/// One switcher entry in either appearance:
/// - App Icons: a genuinely large application icon dominates the tile.
/// - Window Previews: a window snapshot covering its canvas, with the app icon as a
///   corner badge; until (or unless) a preview arrives, a quiet fixed-size
///   skeleton remains behind that same corner-aligned badge.
/// Titles and optional metadata use one shared native typography hierarchy.
/// Hovering reveals an overlay close control that
/// routes through the same confirmation flow as Delete.
final class SwitcherTileView: NSView {
    struct Metrics {
        let tileSize: NSSize
        let contentHeight: CGFloat  // icon or preview area height
        /// The App Icons icon's side; Window Previews draws no icon there.
        var iconSize: CGFloat = 0

        /// `iconSize` is `Preferences.iconSize` (#145).
        static func appIcons(
            iconSize: CGFloat = CGFloat(Preferences.Defaults.iconSize), showTabCounts: Bool
        ) -> Metrics {
            let contentHeight = DesignTokens.appIconsContentHeight(iconSize: iconSize)
            return Metrics(
                tileSize: NSSize(
                    width: DesignTokens.appIconsTileWidth(iconSize: iconSize),
                    height: DesignTokens.tileHeight(
                        contentHeight: contentHeight, showMetadata: showTabCounts)),
                contentHeight: contentHeight,
                iconSize: iconSize)
        }

        /// Preview containers share one fixed canvas shape, so every card is
        /// identical; any window covers it (#127). `canvasWidth` is
        /// `Preferences.thumbnailWidth` (#140).
        static func windowPreviews(canvasWidth: CGFloat, showTabCounts: Bool) -> Metrics {
            let contentHeight = DesignTokens.previewContentHeight(width: canvasWidth)
            return Metrics(
                tileSize: NSSize(
                    width: canvasWidth + DesignTokens.tileLabelInset * 2,
                    height: DesignTokens.tileHeight(
                        contentHeight: contentHeight,
                        showMetadata: showTabCounts)),
                contentHeight: contentHeight)
        }

        /// App Icons ignores `canvasWidth`, and Window Previews `iconSize`.
        static func metrics(
            for mode: AppearanceMode,
            showTabCounts: Bool,
            canvasWidth: CGFloat,
            iconSize: CGFloat = CGFloat(Preferences.Defaults.iconSize)
        ) -> Metrics {
            mode == .appIcons
                ? .appIcons(iconSize: iconSize, showTabCounts: showTabCounts)
                : .windowPreviews(canvasWidth: canvasWidth, showTabCounts: showTabCounts)
        }

        /// The metrics `preferences` asks for now. The controller's shared
        /// multi-display limits and each panel's own grid read this one place,
        /// so they never size tiles differently (#145).
        @MainActor
        static func current(_ preferences: Preferences, mode: AppearanceMode? = nil) -> Metrics {
            metrics(
                for: mode ?? preferences.appearanceMode,
                showTabCounts: preferences.showTabCounts,
                canvasWidth: CGFloat(preferences.thumbnailWidth),
                iconSize: CGFloat(preferences.iconSize))
        }
    }

    /// Everything `configure` renders from its arguments. The panel compares
    /// it to skip tiles whose data did not change (TileReusePlan, #119); the
    /// preview image is not part of it, because deliveries reach the tile
    /// directly by window id.
    struct Content: Equatable {
        let displayTitle: String
        let appName: String
        let icon: NSImage?
        let tabCount: Int?
        let mode: AppearanceMode
        let showTabCounts: Bool
        /// Part of the content so a width change reconfigures a pooled tile
        /// instead of keeping its old metrics (#140).
        let canvasWidth: CGFloat
        /// Part of the content so an icon-size change reconfigures a pooled
        /// tile instead of keeping its old metrics (#145).
        let iconSize: CGFloat
        /// Part of the content so a setting change reconfigures a pooled tile (#144).
        let titleTruncation: TitleTruncation
        let shortcutLabel: String?

        init(
            item: SwitcherItem, mode: AppearanceMode, showTabCounts: Bool, canvasWidth: CGFloat,
            iconSize: CGFloat = CGFloat(Preferences.Defaults.iconSize),
            titleTruncation: TitleTruncation = Preferences.Defaults.titleTruncation
        ) {
            shortcutLabel = item.shortcut?.label
            displayTitle = item.displayTitle
            appName = item.appName
            icon = item.icon
            tabCount = item.tabCount
            self.mode = mode
            self.showTabCounts = showTabCounts
            self.canvasWidth = canvasWidth
            self.iconSize = iconSize
            self.titleTruncation = titleTruncation
        }

        static func == (lhs: Content, rhs: Content) -> Bool {
            // an app's icon is one cached instance, so identity is the cheap,
            // exact test; comparing image data would cost more than a redraw
            lhs.displayTitle == rhs.displayTitle && lhs.appName == rhs.appName
                && lhs.icon === rhs.icon && lhs.tabCount == rhs.tabCount
                && lhs.mode == rhs.mode && lhs.showTabCounts == rhs.showTabCounts
                && lhs.canvasWidth == rhs.canvasWidth && lhs.iconSize == rhs.iconSize
                && lhs.titleTruncation == rhs.titleTruncation
                && lhs.shortcutLabel == rhs.shortcutLabel
        }
    }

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

        titleLabel.font = .systemFont(
            ofSize: DesignTokens.titleFontSize,
            weight: DesignTokens.titleFontWeight)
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

        tabsLabel.font = .systemFont(
            ofSize: DesignTokens.metadataFontSize,
            weight: DesignTokens.metadataFontWeight)
        tabsLabel.textColor = .secondaryLabelColor
        tabsLabel.alignment = .center
        tabsLabel.lineBreakMode = .byTruncatingTail
        addSubview(tabsLabel)

        closeButton.isBordered = false
        closeButton.bezelStyle = .regularSquare
        closeButton.target = self
        closeButton.action = #selector(closeClicked)
        closeButton.toolTip = String(localized: "Close Window")
        closeButton.setAccessibilityLabel(String(localized: "Close Window"))
        closeButton.isHidden = true
        addSubview(closeButton)
        keycapView.isHidden = true
        addSubview(keycapView)

        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        // essential actions stay keyboard-reachable (Delete); this mirrors the
        // hover control for VoiceOver users
        setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name: String(localized: "Close Window")) { [weak self] in
                self?.onCloseRequest?()
                return true
            }
        ])

        applySelectionStyle()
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

    /// How to reach `item` by its letter (#139), or nil when it has none. The
    /// tile's hint and the selection announcement both speak it, because the
    /// announcement is all VoiceOver hears while the switcher is open.
    static func shortcutHint(for item: SwitcherItem) -> String? {
        item.shortcut.map { shortcut in
            String(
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
        preview: NSImage?,
        presentation: PreviewPresentationState = .loading
    ) {
        shown = (
            item.id,
            Content(
                item: item, mode: mode, showTabCounts: showTabCounts, canvasWidth: canvasWidth,
                iconSize: iconSize, titleTruncation: titleTruncation)
        )
        self.mode = mode
        self.showTabCounts = showTabCounts
        metrics = Metrics.metrics(
            for: mode, showTabCounts: showTabCounts, canvasWidth: canvasWidth, iconSize: iconSize)
        let tabsText = Self.tabsText(for: item)
        iconView.image = item.icon
        badgeIconView.image = item.icon
        setTypography(title: item.displayTitle, truncation: titleTruncation, metadata: tabsText)
        tabsLabel.isHidden = !showTabCounts
        setAccessibilityLabel(Self.accessibilityText(for: item, showTabCounts: showTabCounts))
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

    override func layout() {
        super.layout()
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
            // The snapshot covers the fixed canvas (aspect-fill) and the
            // canvas's rounded clip trims the overflow (#127).
            previewClipView.frame = contentBox
            previewView.frame = PreviewCaptureSizing.filledRect(
                imageSize: previewView.image?.size,
                in: NSRect(origin: .zero, size: contentBox.size))
            previewShadowView.frame = contentBox
            previewShadowView.layer?.shadowPath = CGPath(
                roundedRect: CGRect(origin: .zero, size: contentBox.size),
                cornerWidth: DesignTokens.previewCornerRadius,
                cornerHeight: DesignTokens.previewCornerRadius, transform: nil)
            // Both overlays belong to the fixed display-aspect canvas, never
            // the source image's fitted bounds.
            let badge = DesignTokens.previewBadgeSize
            badgeIconView.frame = NSRect(
                x: contentBox.maxX - badge + DesignTokens.previewOverlayOverlap,
                y: contentBox.minY - DesignTokens.previewOverlayOverlap,
                width: badge, height: badge)
        } else if mode == .windowPreviews {
            // placeholder card keeps the geometry stable until a snapshot fades in
            previewSurfaceView.frame = contentBox
            let badge = DesignTokens.previewBadgeSize
            badgeIconView.frame = NSRect(
                x: contentBox.maxX - badge + DesignTokens.previewOverlayOverlap,
                y: contentBox.minY - DesignTokens.previewOverlayOverlap,
                width: badge, height: badge)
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
            x: DesignTokens.tileLabelInset,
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
            x: DesignTokens.tileLabelInset,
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

    private func applySelectionStyle() {
        // Both appearances use one background plate for selection; previews
        // never stack a neutral border and a focus ring.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let emphasized = isHovered
            let fill: NSColor
            if mode == .appIcons {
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
    private var titleWidth: CGFloat { metrics.tileSize.width - DesignTokens.tileLabelInset * 2 }

    private static let titleAttributes: [NSAttributedString.Key: Any] = {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        return [
            .font: NSFont.systemFont(
                ofSize: DesignTokens.titleFontSize,
                weight: DesignTokens.titleFontWeight),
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
        return truncation == .end ? shortened : cuttingOverlongWords(shortened)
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
        let visible = Self.visibleTitle(title, truncation: truncation, width: titleWidth)
        titleLabel.attributedStringValue = NSAttributedString(
            string: visible, attributes: Self.titleAttributes)
        // a cut title shows in full on hover, as VoiceOver already reads it
        let cut = visible != title || Self.titleHeight(title, width: titleWidth) > DesignTokens.titleZoneHeight
        toolTip = cut ? title : nil

        let metadataParagraph = NSMutableParagraphStyle()
        metadataParagraph.alignment = .center
        metadataParagraph.lineBreakMode = .byTruncatingTail
        tabsLabel.attributedStringValue = NSAttributedString(
            string: metadata,
            attributes: [
                .font: NSFont.systemFont(
                    ofSize: DesignTokens.metadataFontSize,
                    weight: DesignTokens.metadataFontWeight),
                .foregroundColor: NSColor.secondaryLabelColor,
                .kern: DesignTokens.metadataLetterSpacing,
                .paragraphStyle: metadataParagraph,
            ])
    }

    func refreshMotionPreference() {
        skeletonView.refreshAnimation()
    }

    /// Selection color is CGColor-backed; refresh when the appearance flips.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applySelectionStyle()
    }

    // MARK: - Hover close control (overlay: never shifts layout)

    override func updateTrackingAreas() {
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

    override func mouseEntered(with event: NSEvent) {
        guard !suppressHoverForRendering else { return }
        isHovered = true
        closeButton.isHidden = false
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        closeButton.isHidden = true
    }

    /// Pooled tiles can be hidden/reused while a stale hover state lingers.
    func resetHoverState() {
        isHovered = false
        closeButton.isHidden = true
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
    override func accessibilityPerformPress() -> Bool {
        guard let onClick else { return false }
        onClick()
        return true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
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
