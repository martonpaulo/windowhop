import SwiftUI
import WindowHopKit

/// A live miniature of the switcher panel for Settings › Appearance (#142):
/// three tiles of the chosen style laid out by `SwitcherPanelGeometry`, the
/// same geometry as the real panel, with the chosen padding and thumbnail
/// width (#140). The scale is taken at the largest padding and the default
/// width, so a padding change shows as the panel growing or shrinking around
/// the same tiles; a width or an App Icons icon size (#145) above the default
/// lowers it only as far as the panel must to fit. No animation; hidden from
/// VoiceOver, since the slider already speaks the value.
struct PanelSpacingPreview: View {
    let mode: AppearanceMode
    let showTabCounts: Bool
    let padding: Double
    let canvasWidth: Double
    let iconSize: Double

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

    var body: some View {
        let layout = Self.layout(
            mode: mode, showTabCounts: showTabCounts, padding: padding, canvasWidth: canvasWidth,
            iconSize: iconSize)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(
                cornerRadius: DesignTokens.panelCornerRadius * layout.scale,
                style: .continuous
            )
            .fill(.background.secondary)
            .overlay(
                RoundedRectangle(
                    cornerRadius: DesignTokens.panelCornerRadius * layout.scale,
                    style: .continuous
                )
                .strokeBorder(.separator))
            ForEach(layout.tileFrames.indices, id: \.self) { index in
                let frame = layout.tileFrames[index]
                tile(index: index, scale: layout.scale)
                    .frame(width: frame.width, height: frame.height)
                    .background(
                        RoundedRectangle(cornerRadius: DesignTokens.cardCornerRadius * layout.scale)
                            .fill(index == 1 ? selectionFill : .clear)
                    )
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
        .frame(width: layout.panelSize.width, height: layout.panelSize.height)
        .frame(
            width: DesignTokens.settingsSpacingPreviewWidth,
            height: DesignTokens.settingsSpacingPreviewHeight
        )
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    /// One tile's content, at the real tile's proportions: the app icon, or
    /// a window with the app's colour, above a title line; in List, a small
    /// icon beside the title line (#147).
    @ViewBuilder
    private func tile(index: Int, scale: CGFloat) -> some View {
        if mode.usesListLayout {
            listRow(index: index, scale: scale)
        } else {
            gridTile(index: index, scale: scale)
        }
    }

    private func listRow(index: Int, scale: CGFloat) -> some View {
        let icon = DesignTokens.listIconSize * scale
        let color = StyleThumbnail.apps[index % StyleThumbnail.apps.count].color
        return HStack(spacing: DesignTokens.listIconTitleGap * scale) {
            RoundedRectangle(cornerRadius: DesignTokens.cardCornerRadius * scale * 0.6)
                .fill(color.gradient)
                .frame(width: icon, height: icon)
            Capsule()
                .fill(Color.secondary.opacity(0.5))
                .frame(
                    width: icon * DesignTokens.settingsSpacingPreviewListTitleScales[index % 3],
                    height: max(1, icon * 0.3))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DesignTokens.listRowHorizontalInset * scale)
    }

    private func gridTile(index: Int, scale: CGFloat) -> some View {
        let metrics = SwitcherTileView.Metrics.metrics(
            for: mode, showTabCounts: showTabCounts, canvasWidth: CGFloat(canvasWidth),
            iconSize: CGFloat(iconSize))
        let inset = DesignTokens.tileLabelInset * scale
        let contentHeight = metrics.contentHeight * scale
        let contentWidth =
            mode == .appIcons ? contentHeight : (metrics.tileSize.width - DesignTokens.tileLabelInset * 2) * scale
        let color = StyleThumbnail.apps[index % StyleThumbnail.apps.count].color
        return VStack(spacing: inset) {
            RoundedRectangle(cornerRadius: DesignTokens.cardCornerRadius * scale)
                .fill(mode == .appIcons ? AnyShapeStyle(color.gradient) : AnyShapeStyle(color.opacity(0.35)))
                .frame(width: contentWidth, height: contentHeight)
            Capsule()
                .fill(Color.secondary.opacity(0.5))
                .frame(width: contentWidth * 0.6, height: max(1, inset * 0.75))
            Spacer(minLength: 0)
        }
        .padding(.top, DesignTokens.contentTopInset * scale)
    }

    /// The real panel's selection, as `StyleThumbnail` draws it.
    private var selectionFill: Color {
        mode.capturesWindowPreviews ? Color.accentColor.opacity(0.78) : Color.primary.opacity(0.14)
    }
}
