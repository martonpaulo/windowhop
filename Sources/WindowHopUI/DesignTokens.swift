import AppKit
import WindowHopKit

/// Every size, inset, radius, and font size the switcher UI uses, in one place.
/// Tuned against the native macOS ⌘⇥ switcher's proportions. Views never hardcode
/// dimensions — change a token here and every surface follows.
enum DesignTokens {
    // MARK: Panel chrome
    // The panel's padding is a user choice: `Preferences.panelPadding` (#142).
    static let panelCornerRadius: CGFloat = 28
    /// The grid may use up to this fraction of the screen's width/height.
    static let panelMaxWidthFraction: CGFloat = 0.88
    static let panelMaxHeightFraction: CGFloat = 0.85
    /// Settings is a compact global overlay. Most of the hit target remains
    /// inside the panel while a small named overlap keeps it attached to the
    /// outer top-right corner.
    static let chromeButtonHitSize: CGFloat = 44
    static let chromeButtonSymbolSize: CGFloat = 32
    /// The permission glyph sits inside the same chrome control as the gear but
    /// reads as a status badge, so it is deliberately smaller.
    static let permissionGlyphSymbolSize: CGFloat = chromeButtonSymbolSize * 0.72
    static let chromeButtonOutsideOverlap: CGFloat = 10
    /// The panel padding the chrome controls were placed for; a smaller one
    /// moves them outward by the difference (#142).
    static let chromeButtonDesignPadding: CGFloat = 16

    // MARK: Settings window
    /// Every pane has this one size, so the window never resizes (#203). The
    /// height holds General in its tallest state (601 pt: Accessibility missing
    /// and a login item problem), Switcher (429 pt), About with an update
    /// (474 pt) and Diagnostics (231 pt and a row per app). Shortcuts (780 pt)
    /// and Appearance (691 to 1160 pt) scroll: holding them too would leave the
    /// other four more than half empty.
    static let settingsPaneWidth: CGFloat = 560
    static let settingsPaneHeight: CGFloat = 610
    /// Room for the title bar, the toolbar, and a margin, taken from the
    /// display's usable height to shorten the panes on a small display.
    static let settingsWindowChromeAllowance: CGFloat = 120
    static let settingsPaneMinimumHeight: CGFloat = 320
    /// Holds the recording prompt, the widest title the recorder shows: about
    /// 254 pt for a rounded button with the 13 pt system font (#131).
    static let settingsRecorderWidth: CGFloat = 260
    static let settingsAboutIconSize: CGFloat = 64
    static let settingsAboutTitleSpacing: CGFloat = 3
    static let settingsAboutHeaderPadding: CGFloat = 4
    static let settingsAboutFooterSpacing: CGFloat = 6
    static let settingsAboutLinkSpacing: CGFloat = 20
    /// The General status row: the app icon beside the on/off sentence.
    static let settingsStatusIconSize: CGFloat = 32
    static let settingsStatusSpacing: CGFloat = 12
    /// Session keys in Shortcuts, drawn as key caps.
    static let settingsKeyCapMinWidth: CGFloat = 14
    static let settingsKeyCapHorizontalPadding: CGFloat = 6
    static let settingsKeyCapVerticalPadding: CGFloat = 2
    static let settingsKeyCapCornerRadius: CGFloat = 5
    static let settingsKeyCapStrokeWidth: CGFloat = 1
    static let settingsKeyCapSpacing: CGFloat = 4
    /// The App Icons / Window Previews thumbnails in Appearance › Style.
    static let settingsStyleOptionSpacing: CGFloat = 24
    static let settingsStyleLabelSpacing: CGFloat = 6
    static let settingsStylePickerPadding: CGFloat = 6
    static let settingsStyleThumbnailWidth: CGFloat = 140
    static let settingsStyleThumbnailHeight: CGFloat = 80
    static let settingsStyleThumbnailCornerRadius: CGFloat = 8
    static let settingsStyleThumbnailItemSpacing: CGFloat = 6
    /// The Panel padding miniature in Appearance › Spacing: the box the panel
    /// drawn at the largest padding fits, at one fixed scale (#142).
    static let settingsSpacingPreviewWidth: CGFloat = 320
    static let settingsSpacingPreviewHeight: CGFloat = 120
    /// The List rows' title lines in the Panel padding miniature, in icon widths (#147).
    static let settingsSpacingPreviewListTitleScales: [CGFloat] = [6, 4.5, 5.2]
    /// The desktop behind that panel, and the panel's own surface (#203): the
    /// real one is system glass, which an offscreen render cannot draw.
    static let settingsPreviewDesktopMargin: CGFloat = 14
    static let settingsPreviewDesktopOpacity: Double = 0.7
    static let settingsPreviewPanelOpacity: Double = 0.82
    static let settingsPreviewPanelShadowOpacity: Double = 0.3
    static let settingsPreviewPanelShadowRadius: CGFloat = 8
    static let settingsPreviewPanelShadowOffset: CGFloat = 3
    /// The accent ring around the selected window stays visible at this scale.
    static let settingsPreviewSelectionMinimumInset: CGFloat = 1.5
    /// A title drawn as a line, in the real tile's points and content widths.
    static let settingsPreviewTitleLineHeight: CGFloat = 8
    static let settingsPreviewCountLineFraction: CGFloat = 0.3
    static let settingsPreviewTitleLineFractions: [CGFloat] = [0.7, 0.5, 0.6]
    static var settingsPreviewDesktopColors: [NSColor] { [.systemIndigo, .systemBlue, .systemTeal] }
    /// The selected miniature tile's plate, as in the real panel.
    static let settingsStyleThumbnailSelectionPadding: CGFloat = 3
    static let settingsStyleThumbnailSelectionCornerRadius: CGFloat = 8
    /// App Icons miniature: three coloured icons with a white glyph.
    static let settingsStyleThumbnailIconSize: CGFloat = 28
    static let settingsStyleThumbnailIconCornerRadius: CGFloat = 7
    static let settingsStyleThumbnailGlyphSize: CGFloat = 13
    /// Window Previews miniature: three small windows (title bar with the
    /// window buttons, lines of content) with an app badge in the corner.
    static let settingsStyleThumbnailPreviewWidth: CGFloat = 32
    static let settingsStyleThumbnailPreviewHeight: CGFloat = 24
    static let settingsStyleThumbnailPreviewCornerRadius: CGFloat = 4
    static let settingsStyleThumbnailTitleBarHeight: CGFloat = 7
    static let settingsStyleThumbnailWindowButtonSize: CGFloat = 3
    static let settingsStyleThumbnailWindowButtonSpacing: CGFloat = 2
    static let settingsStyleThumbnailContentInset: CGFloat = 4
    static let settingsStyleThumbnailLineHeight: CGFloat = 2
    static let settingsStyleThumbnailLineSpacing: CGFloat = 3
    static let settingsStyleThumbnailLineFractions: [CGFloat] = [0.8, 0.55, 0.7]
    static let settingsStyleThumbnailBadgeSize: CGFloat = 12
    static let settingsStyleThumbnailBadgeOverlap: CGFloat = 3
    /// What every miniature drawing shades with.
    static let miniatureWindowButtonOpacity: Double = 0.85
    static let miniatureTitleBarOpacity: Double = 0.18
    static let miniatureContentLineOpacity: Double = 0.35
    static let miniatureTitleLineOpacity: Double = 0.5
    // The List miniature (#147): three rows of a small icon and a title.
    static let settingsStyleThumbnailRowHeight: CGFloat = 20
    static let settingsStyleThumbnailRowSpacing: CGFloat = 2
    static let settingsStyleThumbnailRowInset: CGFloat = 5
    static let settingsStyleThumbnailRowOuterInset: CGFloat = 8
    static let settingsStyleThumbnailRowIconSize: CGFloat = 13
    static let settingsStyleThumbnailRowCornerRadius: CGFloat = 5
    static let settingsStyleThumbnailRowTitleWidths: [CGFloat] = [70, 52, 62]
    static let settingsStyleSelectionInset: CGFloat = 3
    static let settingsStyleSelectionWidth: CGFloat = 2.5

    // MARK: Tiles (both appearances)
    /// Preview canvases use this radius for their fixed content and focus ring.
    static let cardCornerRadius: CGFloat = 10
    /// App Icons follows the native switcher idiom: no neutral border, with a
    /// soft rounded selection background around the icon canvas.
    static let iconSelectionPadding: CGFloat = 6
    static let iconSelectionCornerRadius: CGFloat = 18
    /// Preview selection is a single accent-colored plate behind the canvas,
    /// not a border stacked over the image.
    static let previewSelectionPadding: CGFloat = 2
    /// One horizontal rhythm for every row; tiles never manufacture spacing by
    /// changing their own dimensions.
    static let tileSpacing: CGFloat = 18
    /// Full-card separation between wrapped rows. The tile height already
    /// includes preview overlays, title, and metadata; this is the remaining
    /// visual breathing room between complete cards.
    static let tileRowSpacing: CGFloat = 30
    static let tileLabelInset: CGFloat = 8
    /// A title needs this much width for a common word such as "Downloads" (#145).
    static let titleComfortableWidth: CGFloat = 84

    /// The narrow tile of a small icon gives its side space to the title first.
    static func titleInset(tileWidth: CGFloat) -> CGFloat {
        min(tileLabelInset, max(0, (tileWidth - titleComfortableWidth) / 2))
    }
    /// Native system typography, tuned to the public product preview. Font
    /// family remains AppKit-owned so locale, rendering, and accessibility
    /// continue to follow macOS.
    /// The title and metadata fonts every tile, row and expanded preview uses.
    nonisolated static var titleFont: NSFont { .systemFont(ofSize: titleFontSize, weight: titleFontWeight) }
    nonisolated static var metadataFont: NSFont { .systemFont(ofSize: metadataFontSize, weight: metadataFontWeight) }
    static let titleFontSize: CGFloat = 14
    static let titleFontWeight: NSFont.Weight = .medium
    static let titleLetterSpacing: CGFloat = -0.08
    static let metadataFontSize: CGFloat = 12
    static let metadataFontWeight: NSFont.Weight = .regular
    static let metadataLetterSpacing: CGFloat = 0
    /// Titles wrap to two lines before truncating; the zone is always two lines
    /// tall so tiles never resize between one- and two-line titles. A single
    /// line centers vertically inside the zone.
    static let titleZoneHeight: CGFloat = 36
    static let titleMaxLines = 2
    static let metadataHeight: CGFloat = 16
    static let labelBottomInset: CGFloat = 6
    static let titleMetadataSpacing: CGFloat = 1
    static let contentTopInset: CGFloat = 10
    /// The one gap between the bottom of the content (icon or preview) and the
    /// top of the title zone — identical on every card, in both appearances.
    static let contentTitleGap: CGFloat = 12

    /// Tile height derived from the content height, so the label zone and the
    /// content-to-title gap stay identical across appearances and screens.
    static func titleY(showMetadata: Bool) -> CGFloat {
        labelBottomInset + (showMetadata ? metadataHeight + titleMetadataSpacing : 0)
    }

    static func tileHeight(contentHeight: CGFloat, showMetadata: Bool) -> CGFloat {
        titleY(showMetadata: showMetadata) + titleZoneHeight
            + contentTitleGap + contentHeight + contentTopInset
    }

    // MARK: App Icons appearance (density matched to the native switcher)
    // The icon size is a user choice: `Preferences.iconSize` (#145). The tile
    // and its content area follow it, so the icon sits 10 pt inside each side
    // and 2 pt above and below; the default 88 pt gives a 124 × 92 pt tile.
    static let appIconsTileHorizontalAllowance: CGFloat = 36
    static let appIconsContentVerticalAllowance: CGFloat = 4

    static func appIconsTileWidth(iconSize: CGFloat) -> CGFloat {
        iconSize + appIconsTileHorizontalAllowance
    }

    static func appIconsContentHeight(iconSize: CGFloat) -> CGFloat {
        iconSize + appIconsContentVerticalAllowance
    }

    // MARK: Window Previews appearance
    // The canvas width is a user choice: `Preferences.thumbnailWidth` (#140).
    // A tile is that width plus `tileLabelInset` on each side.
    /// Every preview canvas is this fixed shape, so all cards have identical
    /// dimensions; a snapshot covers it and its rounded clip trims the rest
    /// (#127). It is deliberately independent of the monitor:
    /// deriving it from the display made every card a shallow strip on an
    /// ultrawide screen, where previews are hardest to recognize.
    static let previewCanvasAspect: CGFloat = 16.0 / 10.0
    static func previewContentHeight(width: CGFloat) -> CGFloat {
        (width / previewCanvasAspect).rounded()
    }
    static let previewCornerRadius = cardCornerRadius
    /// How far a bottom-right badge overhangs the fixed canvas corner,
    /// independent of the source image's own bounds. The badge's size is a
    /// user choice: `Preferences.previewBadgeSize` (#141).
    static let previewOverlayOverlap: CGFloat = 8
    /// The snapshot's own soft shadow (the capture itself is shadow-free); the
    /// path follows the preview's rounded shape, never a plain rectangle.
    static let previewShadowRadius: CGFloat = 6
    static let previewShadowOpacity: Float = 0.16
    static let previewShadowOffset = CGSize(width: 0, height: -2)

    // MARK: Overlay close control
    static let closeButtonHitSize: CGFloat = 44
    static let closeButtonVisibleSize: CGFloat = 28
    static let closeButtonGlyphSize: CGFloat = 12
    /// The centered control extends beyond the canvas. The panel's padding
    /// holds the overflow, so neither cards nor the visible panel grow for it.
    static let closeButtonLeadingOverflow = max(
        0, closeButtonHitSize / 2 - tileLabelInset)
    static let closeButtonTopOverflow = max(
        0, closeButtonHitSize / 2 - contentTopInset)

    // A tile's letter keycap (#139), at the canvas's top-trailing corner,
    // inside it, opposite Close and above the Window Previews app badge.
    static let tileKeycapHeight: CGFloat = 20
    static let tileKeycapHorizontalPadding: CGFloat = 5
    static let tileKeycapCornerRadius: CGFloat = 5
    static let tileKeycapFontSize: CGFloat = 12
    /// A smaller keycap for an Icon size where the chord (#208) would cover more of the
    /// icon than at the default one (#180), even at the tile's edge.
    static let tileKeycapCompactBelowIconSize: CGFloat = 72
    static let tileKeycapCompactHeight: CGFloat = 16
    static let tileKeycapCompactHorizontalPadding: CGFloat = 3
    static let tileKeycapCompactFontSize: CGFloat = 10
    static let tileKeycapFontWeight: NSFont.Weight = .semibold
    static let tileKeycapCanvasInset: CGFloat = 4
    /// Below the default Icon size the App Icons keycap moves sideways out from
    /// the canvas corner, so it covers the same share of a small icon as of the
    /// default one (#180): its overlap with the icon's trailing edge shrinks with
    /// the icon's area. It moves only sideways, because the Settings control sits
    /// above the last tile's corner. At the default and above it stays put.
    static func tileKeycapOutwardShift(iconSize: CGFloat, keycapWidth: CGFloat) -> CGFloat {
        let standard = CGFloat(Preferences.Defaults.iconSize)
        guard iconSize < standard else { return 0 }
        let iconInset = appIconsTileHorizontalAllowance / 2 - tileLabelInset
        let overlapAtDefault = keycapWidth + tileKeycapCanvasInset - iconInset
        let scale = iconSize / standard
        return overlapAtDefault * (1 - scale * scale)
    }

    // MARK: Switcher › List (#147)
    // One row per window: a small fixed icon, the title on one line, the tab
    // count, and a trailing slot for the letter keycap (#139), so a row's
    // title is as wide with a letter as without one.
    static let listRowHeight: CGFloat = 36
    static let listRowSpacing: CGFloat = 2
    static let listIconSize: CGFloat = 24
    static let listRowHorizontalInset: CGFloat = 10
    static let listIconTitleGap: CGFloat = 10
    static let listTitleAccessoryGap: CGFloat = 12
    static let listKeycapSlotWidth: CGFloat = 40
    /// The panel's corner radius less its default padding, so the plate's
    /// corner nests in the panel's.
    static let listSelectionCornerRadius: CGFloat = 12
    static let listSelectionVerticalInset: CGFloat = 1
    /// Close covers the icon on hover, like a Safari tab's close button; its
    /// hit square barely exceeds the circle, so a click on the rest of the
    /// row still switches to the window.
    static let listCloseHitSize: CGFloat = 24
    static let listCloseVisibleSize: CGFloat = 20
    static let listCloseGlyphSize: CGFloat = 9
    /// AltTab's readable width for its titles style: a fixed 80-character
    /// string measured in the title font, not the longest current title.
    static let listReadableReferenceText = String(
        String(repeating: "abcdefghijklmnopqrstuvwxyz-", count: 3).prefix(80))

    // MARK: Search (#208)
    // Above the tiles from the first letter: a glass, the typed text with a caret,
    // and how many windows it found.
    static let searchFieldHeight: CGFloat = 36
    static let searchFieldGap: CGFloat = 12
    static let searchFieldCornerRadius = listSelectionCornerRadius
    /// Wide enough for a few words; the grid styles centre it over their tiles, and
    /// List makes it as wide as its rows.
    static let searchFieldMaximumWidth: CGFloat = 460
    /// What the panel is widened to when one or two windows are listed, so the text,
    /// the count and the message for no match always fit.
    static let searchMinimumContentWidth: CGFloat = 320
    static let searchMinimumContentHeight: CGFloat = 56
    static let searchSymbolSize: CGFloat = 15
    static let searchFontSize: CGFloat = 16
    static let searchItemSpacing: CGFloat = 10
    static let searchCaretWidth: CGFloat = 2
    static let searchCaretHeight: CGFloat = 20
    static let searchCaretGap: CGFloat = 1
    static let searchMessageSpacing: CGFloat = 4
    static var searchFieldFill: NSColor { iconEmphasisFill }

    // MARK: Preview skeleton (while loading or unavailable)
    static let previewFillInFadeDuration: TimeInterval = 0.15
    /// Crossfade used when a fresh capture replaces a cached snapshot mid-session.
    static let previewRefreshFadeDuration: TimeInterval = 0.25
    static let previewSkeletonPulseDuration: TimeInterval = 1.15
    static let previewSkeletonMinimumOpacity: Float = 0.5
    static let previewSkeletonTitleBarHeight: CGFloat = 17
    static let previewSkeletonInset: CGFloat = 12
    static let previewSkeletonDotSize: CGFloat = 4
    static let previewSkeletonDotSpacing: CGFloat = 5
    static let previewSkeletonLineHeight: CGFloat = 6
    static let previewSkeletonLineSpacing: CGFloat = 8
    static let previewSkeletonLineRadius: CGFloat = 3
    static let previewSkeletonLoadingLineFractions: [CGFloat] = [0.72, 0.88, 0.58, 0.81, 0.66]
    static let previewSkeletonUnavailableLineFractions: [CGFloat] = [0.62, 0.78, 0.48]

    // MARK: Colors
    static var iconSelectionFill: NSColor { .labelColor.withAlphaComponent(0.14) }
    static var iconEmphasisFill: NSColor { .labelColor.withAlphaComponent(0.075) }
    static var previewSelectionFill: NSColor {
        NSColor.keyboardFocusIndicatorColor.withAlphaComponent(0.78)
    }
    static var previewEmphasisFill: NSColor {
        NSColor.keyboardFocusIndicatorColor.withAlphaComponent(0.14)
    }
    /// A semantic, adaptive canvas surface makes letterboxing and placeholders
    /// intentional without framing every window with a gray rectangle.
    static var previewSurfaceFill: NSColor {
        NSColor.controlBackgroundColor.withAlphaComponent(0.76)
    }
    static var previewSkeletonChromeFill: NSColor {
        .separatorColor.withAlphaComponent(0.22)
    }
    static var previewSkeletonDotFill: NSColor {
        .tertiaryLabelColor.withAlphaComponent(0.42)
    }
    static var previewSkeletonLineFill: NSColor {
        .tertiaryLabelColor.withAlphaComponent(0.28)
    }
    static var previewSkeletonUnavailableLineFill: NSColor {
        .tertiaryLabelColor.withAlphaComponent(0.16)
    }
    static let settingsVisibilityFadeDuration: TimeInterval = 0.14

    // MARK: Expanded dwell preview
    static let expandedPreviewMinimumWidth: CGFloat = 720
    static let expandedPreviewMinimumHeight: CGFloat = 440
    static let expandedPreviewPanelInset: CGFloat = 24
    static let expandedPreviewTitleHeight: CGFloat = 34
    static let expandedPreviewBadgeInset: CGFloat = 10
    static let expandedPreviewCornerRadius: CGFloat = 16

    /// The expanded dwell presentation wraps its snapshot: the canvas takes the
    /// captured window's own shape, so the image fills it with no wasted
    /// surface and is never upscaled. Sizing it from the grid panel's measured
    /// frame instead made it a letterbox on wide displays, and a fixed ratio
    /// left a small image floating in a screen-sized panel.
    ///
    /// `imageSize` nil (nothing captured yet) falls back to the shared
    /// `previewCanvasAspect`, so the panel never jumps between shapes for the
    /// same window once its image arrives.
    static func expandedPreviewPanelSize(
        imageSize: CGSize?,
        visibleFrame: CGSize
    ) -> CGSize {
        let chrome = CGSize(
            width: expandedPreviewPanelInset * 2,
            height: expandedPreviewPanelInset * 2 + expandedPreviewTitleHeight)
        let aspect: CGFloat
        if let imageSize, imageSize.width > 0, imageSize.height > 0 {
            aspect = imageSize.width / imageSize.height
        } else {
            aspect = previewCanvasAspect
        }
        // the canvas may grow to the image's own points, but never past the
        // screen fractions or below the documented minimum
        let maxCanvas = CGSize(
            width: max(1, visibleFrame.width * panelMaxWidthFraction - chrome.width),
            height: max(1, visibleFrame.height * panelMaxHeightFraction - chrome.height))
        let minCanvas = CGSize(
            width: expandedPreviewMinimumWidth - chrome.width,
            height: expandedPreviewMinimumHeight - chrome.height)
        var canvasWidth = min(imageSize?.width ?? maxCanvas.width, maxCanvas.width)
        canvasWidth = max(canvasWidth, min(minCanvas.width, maxCanvas.width))
        canvasWidth = min(canvasWidth, maxCanvas.height * aspect)
        var canvasHeight = canvasWidth / aspect
        if canvasHeight < minCanvas.height {
            canvasHeight = min(minCanvas.height, maxCanvas.height)
            canvasWidth = min(canvasHeight * aspect, maxCanvas.width)
        }
        return CGSize(
            width: canvasWidth + chrome.width,
            height: canvasHeight + chrome.height)
    }
    /// Panel material for the offscreen render harness only (`--render-ui`):
    /// the live panel uses the system glass effect (see SwitcherPanel), which
    /// cacheDisplay cannot rasterize.
    static let panelMaterial: NSVisualEffectView.Material = .hudWindow
    /// Overlay controls use the Apple badge idiom (notification/Safari-tab
    /// close): a filled gray circle with a white glyph — legible on any content.
    static var overlayGlyphColor: NSColor { .white }
    static var overlayCircleColor: NSColor { NSColor(white: 0.3, alpha: 0.85) }
    /// The Close circle under the pointer: Close is destructive.
    static var overlayDestructiveCircleColor: NSColor { .systemRed }

    // MARK: First-run permission onboarding
    static let onboardingStackSpacing: CGFloat = 16
    static let onboardingSymbolSize: CGFloat = 44
    static let onboardingPadding: CGFloat = 28
    static let onboardingWidth: CGFloat = 460
}
