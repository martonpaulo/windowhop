import SwiftUI
import WindowHopKit

/// A live miniature of the switcher panel for Settings › Appearance (#142):
/// three tiles of the chosen style laid out by `SwitcherPanelGeometry`, the
/// same geometry as the real panel, with the chosen padding and thumbnail
/// width (#140). The scale is taken at the largest padding and the default
/// width, so a padding change shows as the panel growing or shrinking around
/// the same tiles; a width or an App Icons icon size (#145) above the default
/// lowers it only as far as the panel must to fit.
///
/// It is a picture, not a control (#203): the panel floats over a desktop, its
/// apps and selection are drawn as the real panel draws them, it ignores the
/// pointer and the keyboard, and VoiceOver reads it as one image.
struct PanelSpacingPreview: View {
    let mode: AppearanceMode
    let showTabCounts: Bool
    let padding: Double
    let canvasWidth: Double
    let iconSize: Double
    var badgeStyle = PreviewBadgeStyle()

    static let tileCount = 3

    /// The miniature's layout in its own points: the panel size and the tile
    /// frames, y down from the panel's top-left corner, both already scaled.
    struct Layout: Equatable {
        let scale: CGFloat
        let panelSize: CGSize
        let tileFrames: [CGRect]
    }

    static func layout(
        mode: AppearanceMode, showTabCounts: Bool, padding: Double, canvasWidth: Double,
        iconSize: Double = Preferences.Defaults.iconSize
    ) -> Layout {
        func geometry(_ padding: Double, _ canvasWidth: Double, _ iconSize: Double) -> SwitcherPanelGeometry {
            let metrics = SwitcherTileView.Metrics.metrics(
                for: mode, showTabCounts: showTabCounts, canvasWidth: CGFloat(canvasWidth),
                iconSize: CGFloat(iconSize))
            // List stacks its rows in one column, as the panel does (#147)
            let list = mode.usesListLayout
            return SwitcherPanelGeometry(
                tileSize: metrics.tileSize,
                tileCount: tileCount, columns: list ? 1 : tileCount,
                maxVisibleRows: list ? tileCount : 1, padding: CGFloat(padding),
                spacing: metrics.columnSpacing, rowSpacing: metrics.rowSpacing)
        }
        func fit(_ canvasWidth: Double, _ iconSize: Double) -> CGFloat {
            let largest = geometry(PointSetting.panelPadding.range.upperBound, canvasWidth, iconSize).panelSize
            return min(
                DesignTokens.settingsSpacingPreviewWidth / largest.width,
                DesignTokens.settingsSpacingPreviewHeight / largest.height)
        }
        let scale = min(
            fit(Preferences.Defaults.thumbnailWidth, Preferences.Defaults.iconSize),
            fit(
                max(canvasWidth, Preferences.Defaults.thumbnailWidth),
                max(iconSize, Preferences.Defaults.iconSize)))
        let current = geometry(padding, canvasWidth, iconSize)
        let inset = CGFloat(padding)
        return Layout(
            scale: scale,
            panelSize: CGSize(
                width: current.panelSize.width * scale,
                height: current.panelSize.height * scale),
            tileFrames: current.tileFrames.map { frame in
                // grid coordinates are y up; SwiftUI draws y down
                CGRect(
                    x: (inset + frame.minX) * scale,
                    y: (current.panelSize.height - inset - frame.maxY) * scale,
                    width: frame.width * scale,
                    height: frame.height * scale)
            })
    }

    private var metrics: SwitcherTileView.Metrics {
        .metrics(
            for: mode, showTabCounts: showTabCounts, canvasWidth: CGFloat(canvasWidth),
            iconSize: CGFloat(iconSize))
    }

    var body: some View {
        let layout = Self.layout(
            mode: mode, showTabCounts: showTabCounts, padding: padding, canvasWidth: canvasWidth,
            iconSize: iconSize)
        let panelShape = RoundedRectangle(
            cornerRadius: DesignTokens.panelCornerRadius * layout.scale, style: .continuous)
        ZStack(alignment: .topLeading) {
            panelShape
                .fill(Color(nsColor: .windowBackgroundColor).opacity(DesignTokens.settingsPreviewPanelOpacity))
                .overlay(panelShape.strokeBorder(.separator))
                .shadow(
                    color: .black.opacity(DesignTokens.settingsPreviewPanelShadowOpacity),
                    radius: DesignTokens.settingsPreviewPanelShadowRadius,
                    y: DesignTokens.settingsPreviewPanelShadowOffset)
            ForEach(layout.tileFrames.indices, id: \.self) { index in
                let frame = layout.tileFrames[index]
                tile(index: index, scale: layout.scale)
                    .frame(width: frame.width, height: frame.height, alignment: .topLeading)
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
        .frame(width: layout.panelSize.width, height: layout.panelSize.height, alignment: .topLeading)
        .frame(maxWidth: .infinity)
        .frame(height: DesignTokens.settingsSpacingPreviewHeight + DesignTokens.settingsPreviewDesktopMargin * 2)
        .background(
            LinearGradient(
                colors: DesignTokens.settingsPreviewDesktopColors.map { Color(nsColor: $0) },
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .opacity(DesignTokens.settingsPreviewDesktopOpacity)
        )
        .clipShape(
            RoundedRectangle(cornerRadius: DesignTokens.settingsStyleThumbnailCornerRadius, style: .continuous)
        )
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel("Picture of the switcher with three windows, in the chosen style and spacing")
    }

    /// One tile's content at the real tile's proportions, the second one selected.
    @ViewBuilder
    private func tile(index: Int, scale: CGFloat) -> some View {
        if mode.usesListLayout {
            listRow(index: index, scale: scale)
        } else {
            gridTile(index: index, scale: scale)
        }
    }

    private func titleLine(width: CGFloat, scale: CGFloat) -> some View {
        Capsule()
            .fill(Color.secondary.opacity(DesignTokens.miniatureTitleLineOpacity))
            .frame(width: width, height: DesignTokens.settingsPreviewTitleLineHeight * scale)
    }

    /// `layoutListRow`'s row: a plate across it, a small icon, a title line (#147).
    private func listRow(index: Int, scale: CGFloat) -> some View {
        let icon = DesignTokens.listIconSize * scale
        return HStack(spacing: DesignTokens.listIconTitleGap * scale) {
            MiniatureAppIcon(index: index, size: icon)
            titleLine(width: icon * DesignTokens.settingsSpacingPreviewListTitleScales[index], scale: scale)
        }
        .padding(.horizontal, DesignTokens.listRowHorizontalInset * scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            selectionPlate(index: index, radius: DesignTokens.listSelectionCornerRadius * scale)
                .padding(.vertical, DesignTokens.listSelectionVerticalInset * scale)
        }
    }

    /// `SwitcherTileView.layout`'s card: the icon or window in its content box
    /// with the selection plate just around it, and the title below.
    private func gridTile(index: Int, scale: CGFloat) -> some View {
        let icons = mode == .appIcons
        let content = CGSize(
            width: (metrics.tileSize.width - DesignTokens.tileLabelInset * 2) * scale,
            height: metrics.contentHeight * scale)
        let windowRadius = DesignTokens.previewCornerRadius * scale
        let platePadding =
            icons
            ? DesignTokens.iconSelectionPadding * scale
            : max(DesignTokens.previewSelectionPadding * scale, DesignTokens.settingsPreviewSelectionMinimumInset)
        let plateRadius =
            icons ? DesignTokens.iconSelectionCornerRadius * scale : windowRadius + platePadding
        return VStack(spacing: 0) {
            Group {
                if icons {
                    MiniatureAppIcon(index: index, size: CGFloat(iconSize) * scale)
                } else {
                    MiniatureWindow(size: content, cornerRadius: windowRadius)
                        .overlay(alignment: .topLeading) { badge(index: index, canvas: content, scale: scale) }
                }
            }
            .frame(width: content.width, height: content.height)
            .background { selectionPlate(index: index, radius: plateRadius).padding(-platePadding) }
            .padding(.bottom, DesignTokens.contentTitleGap * scale)
            titleLine(width: content.width * DesignTokens.settingsPreviewTitleLineFractions[index], scale: scale)
                .frame(height: DesignTokens.titleZoneHeight * scale)
            if showTabCounts {
                titleLine(width: content.width * DesignTokens.settingsPreviewCountLineFraction, scale: scale)
                    .opacity(DesignTokens.miniatureTitleLineOpacity)
                    .frame(height: DesignTokens.metadataHeight * scale)
                    .padding(.top, DesignTokens.titleMetadataSpacing * scale)
            }
        }
        .padding(.top, DesignTokens.contentTopInset * scale)
        .padding(.horizontal, DesignTokens.tileLabelInset * scale)
    }

    /// The app badge, placed by the rule the real tile uses (#141); that rule
    /// counts y up from the canvas's bottom, SwiftUI down from its top.
    private func badge(index: Int, canvas: CGSize, scale: CGFloat) -> some View {
        let frame = PreviewBadgeLayout.frame(
            canvas: CGRect(origin: .zero, size: canvas), placement: badgeStyle.placement,
            side: PreviewBadgeLayout.tileSide(size: badgeStyle.size, canvasWidth: canvasWidth) * scale,
            cornerOverlap: DesignTokens.previewOverlayOverlap * scale)
        return MiniatureAppIcon(index: index, size: frame.width)
            .offset(x: frame.minX, y: canvas.height - frame.maxY)
    }

    @ViewBuilder
    private func selectionPlate(index: Int, radius: CGFloat) -> some View {
        if index == 1 {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(mode.miniatureSelectionFill)
        }
    }
}
