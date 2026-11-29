import SwiftUI
import WindowHopKit

/// A miniature switcher panel in each style, so the options read apart
/// without their labels (#124): three coloured app icons, three small windows
/// with an app badge in the corner, or three rows of a small icon and a title
/// (#147). The middle entry is selected, drawn as the real panel draws it.
struct StyleThumbnail: View {
    let mode: AppearanceMode

    /// One colour and glyph per miniature app, shared by the icons and the
    /// preview badges so both drawings show the same three apps, and by the
    /// Panel padding miniature.
    static let apps: [(color: Color, symbol: String)] = [
        (.blue, "globe"), (.orange, "note.text"), (.gray, "terminal.fill"),
    ]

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
                ForEach(Self.apps.indices, id: \.self) { index in
                    row(index: index)
                        .background(
                            RoundedRectangle(cornerRadius: DesignTokens.settingsStyleThumbnailRowCornerRadius)
                                .fill(index == 1 ? selectionFill : .clear))
                }
            }
            .padding(.horizontal, DesignTokens.settingsStyleThumbnailRowOuterInset)
        } else {
            HStack(spacing: DesignTokens.settingsStyleThumbnailItemSpacing) {
                ForEach(Self.apps.indices, id: \.self) { index in
                    tile(index: index)
                        .padding(DesignTokens.settingsStyleThumbnailSelectionPadding)
                        .background(
                            RoundedRectangle(
                                cornerRadius: DesignTokens.settingsStyleThumbnailSelectionCornerRadius
                            )
                            .fill(index == 1 ? selectionFill : .clear))
                }
            }
        }
    }

    /// One List row: a small app icon and a title line (#147).
    private func row(index: Int) -> some View {
        HStack(spacing: DesignTokens.settingsStyleThumbnailRowInset) {
            appIcon(index: index, size: DesignTokens.settingsStyleThumbnailRowIconSize)
            Capsule()
                .fill(Color.secondary.opacity(0.5))
                .frame(
                    width: DesignTokens.settingsStyleThumbnailRowTitleWidths[index],
                    height: DesignTokens.settingsStyleThumbnailLineHeight * 2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DesignTokens.settingsStyleThumbnailRowInset)
        .frame(height: DesignTokens.settingsStyleThumbnailRowHeight)
    }

    /// The real panel's selection: a neutral plate behind an icon or a row,
    /// an accent plate behind a preview.
    private var selectionFill: Color {
        mode.capturesWindowPreviews ? Color.accentColor.opacity(0.78) : Color.primary.opacity(0.14)
    }

    @ViewBuilder
    private func tile(index: Int) -> some View {
        switch mode {
        case .appIcons, .list:
            appIcon(index: index, size: DesignTokens.settingsStyleThumbnailIconSize)
        case .windowPreviews:
            miniWindow
                .overlay(alignment: .bottomTrailing) {
                    appIcon(index: index, size: DesignTokens.settingsStyleThumbnailBadgeSize)
                        .offset(
                            x: DesignTokens.settingsStyleThumbnailBadgeOverlap,
                            y: DesignTokens.settingsStyleThumbnailBadgeOverlap)
                }
        }
    }

    private func appIcon(index: Int, size: CGFloat) -> some View {
        let app = Self.apps[index]
        let radius =
            size == DesignTokens.settingsStyleThumbnailIconSize
            ? DesignTokens.settingsStyleThumbnailIconCornerRadius
            : DesignTokens.settingsStyleThumbnailBadgeCornerRadius
        return RoundedRectangle(cornerRadius: radius)
            .fill(app.color.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: app.symbol)
                    .font(
                        .system(
                            size: size * DesignTokens.settingsStyleThumbnailGlyphSize
                                / DesignTokens.settingsStyleThumbnailIconSize,
                            weight: .semibold)
                    )
                    .foregroundStyle(.white)
            }
    }

    private var miniWindow: some View {
        let buttonColors: [Color] = [.red, .yellow, .green]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: DesignTokens.settingsStyleThumbnailWindowButtonSpacing) {
                ForEach(buttonColors.indices, id: \.self) { index in
                    Circle()
                        .fill(buttonColors[index].opacity(0.85))
                        .frame(
                            width: DesignTokens.settingsStyleThumbnailWindowButtonSize,
                            height: DesignTokens.settingsStyleThumbnailWindowButtonSize)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DesignTokens.settingsStyleThumbnailContentInset)
            .frame(height: DesignTokens.settingsStyleThumbnailTitleBarHeight)
            .background(Color.secondary.opacity(0.18))
            VStack(alignment: .leading, spacing: DesignTokens.settingsStyleThumbnailLineSpacing) {
                ForEach(DesignTokens.settingsStyleThumbnailLineFractions.indices, id: \.self) { line in
                    Capsule()
                        .fill(Color.secondary.opacity(0.35))
                        .frame(
                            width: (DesignTokens.settingsStyleThumbnailPreviewWidth
                                - DesignTokens.settingsStyleThumbnailContentInset * 2)
                                * DesignTokens.settingsStyleThumbnailLineFractions[line],
                            height: DesignTokens.settingsStyleThumbnailLineHeight)
                }
            }
            .padding(DesignTokens.settingsStyleThumbnailContentInset)
            Spacer(minLength: 0)
        }
        .frame(
            width: DesignTokens.settingsStyleThumbnailPreviewWidth,
            height: DesignTokens.settingsStyleThumbnailPreviewHeight
        )
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(
            RoundedRectangle(cornerRadius: DesignTokens.settingsStyleThumbnailPreviewCornerRadius))
    }
}
