import SwiftUI
import WindowHopKit

/// A miniature switcher panel in each style, so the options read apart
/// without their labels (#124): three coloured app icons, three small windows
/// with an app badge in the corner, or three rows of a small icon and a title
/// (#147). The middle entry is selected, drawn as the real panel draws it.
struct StyleThumbnail: View {
    let mode: AppearanceMode

    var body: some View {
        entries
            .frame(
                width: DesignTokens.settingsStyleThumbnailWidth,
                height: DesignTokens.settingsStyleThumbnailHeight
            )
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.settingsStyleThumbnailCornerRadius)
                    .fill(.background.secondary)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.settingsStyleThumbnailCornerRadius)
                    .strokeBorder(.separator)
            )
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var entries: some View {
        if mode.usesListLayout {
            VStack(spacing: DesignTokens.settingsStyleThumbnailRowSpacing) {
                ForEach(MiniatureAppIcon.apps.indices, id: \.self) { index in
                    row(index: index)
                        .background(
                            RoundedRectangle(cornerRadius: DesignTokens.settingsStyleThumbnailRowCornerRadius)
                                .fill(index == 1 ? mode.miniatureSelectionFill : .clear))
                }
            }
            .padding(.horizontal, DesignTokens.settingsStyleThumbnailRowOuterInset)
        } else {
            HStack(spacing: DesignTokens.settingsStyleThumbnailItemSpacing) {
                ForEach(MiniatureAppIcon.apps.indices, id: \.self) { index in
                    tile(index: index)
                        .padding(DesignTokens.settingsStyleThumbnailSelectionPadding)
                        .background(
                            RoundedRectangle(
                                cornerRadius: DesignTokens.settingsStyleThumbnailSelectionCornerRadius
                            )
                            .fill(index == 1 ? mode.miniatureSelectionFill : .clear))
                }
            }
        }
    }

    /// One List row: a small app icon and a title line (#147).
    private func row(index: Int) -> some View {
        HStack(spacing: DesignTokens.settingsStyleThumbnailRowInset) {
            MiniatureAppIcon(index: index, size: DesignTokens.settingsStyleThumbnailRowIconSize)
            Capsule()
                .fill(Color.secondary.opacity(DesignTokens.miniatureTitleLineOpacity))
                .frame(
                    width: DesignTokens.settingsStyleThumbnailRowTitleWidths[index],
                    height: DesignTokens.settingsStyleThumbnailLineHeight * 2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DesignTokens.settingsStyleThumbnailRowInset)
        .frame(height: DesignTokens.settingsStyleThumbnailRowHeight)
    }

    @ViewBuilder
    private func tile(index: Int) -> some View {
        switch mode {
        case .appIcons, .list:
            MiniatureAppIcon(index: index, size: DesignTokens.settingsStyleThumbnailIconSize)
        case .windowPreviews:
            MiniatureWindow(
                size: CGSize(
                    width: DesignTokens.settingsStyleThumbnailPreviewWidth,
                    height: DesignTokens.settingsStyleThumbnailPreviewHeight),
                cornerRadius: DesignTokens.settingsStyleThumbnailPreviewCornerRadius
            )
            .overlay(alignment: .bottomTrailing) {
                MiniatureAppIcon(index: index, size: DesignTokens.settingsStyleThumbnailBadgeSize)
                    .offset(
                        x: DesignTokens.settingsStyleThumbnailBadgeOverlap,
                        y: DesignTokens.settingsStyleThumbnailBadgeOverlap)
            }
        }
    }
}
