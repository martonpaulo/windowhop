import SwiftUI
import WindowHopKit

/// A drawn app icon: a coloured rounded square with a white glyph. Every
/// Settings picture of the switcher uses these same three apps.
struct MiniatureAppIcon: View {
    let index: Int
    let size: CGFloat

    static let apps: [(color: Color, symbol: String)] = [
        (.blue, "globe"), (.orange, "note.text"), (.gray, "terminal.fill"),
    ]

    var body: some View {
        let app = Self.apps[index % Self.apps.count]
        let scale = size / DesignTokens.settingsStyleThumbnailIconSize
        RoundedRectangle(
            cornerRadius: DesignTokens.settingsStyleThumbnailIconCornerRadius * scale, style: .continuous
        )
        .fill(app.color.gradient)
        .frame(width: size, height: size)
        .overlay {
            Image(systemName: app.symbol)
                .font(.system(size: DesignTokens.settingsStyleThumbnailGlyphSize * scale, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

/// A drawn window: a title bar with the window buttons above a few lines of
/// content, scaled to fit `size`.
struct MiniatureWindow: View {
    let size: CGSize
    let cornerRadius: CGFloat

    var body: some View {
        let scale = min(
            size.width / DesignTokens.settingsStyleThumbnailPreviewWidth,
            size.height / DesignTokens.settingsStyleThumbnailPreviewHeight)
        let inset = DesignTokens.settingsStyleThumbnailContentInset * scale
        let buttonSize = DesignTokens.settingsStyleThumbnailWindowButtonSize * scale
        let buttonColors: [Color] = [.red, .yellow, .green]
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: DesignTokens.settingsStyleThumbnailWindowButtonSpacing * scale) {
                ForEach(buttonColors.indices, id: \.self) { index in
                    Circle()
                        .fill(buttonColors[index].opacity(DesignTokens.miniatureWindowButtonOpacity))
                        .frame(width: buttonSize, height: buttonSize)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, inset)
            .frame(height: DesignTokens.settingsStyleThumbnailTitleBarHeight * scale)
            .background(Color.secondary.opacity(DesignTokens.miniatureTitleBarOpacity))
            VStack(alignment: .leading, spacing: DesignTokens.settingsStyleThumbnailLineSpacing * scale) {
                ForEach(DesignTokens.settingsStyleThumbnailLineFractions.indices, id: \.self) { line in
                    Capsule()
                        .fill(Color.secondary.opacity(DesignTokens.miniatureContentLineOpacity))
                        .frame(
                            width: (size.width - inset * 2) * DesignTokens.settingsStyleThumbnailLineFractions[line],
                            height: DesignTokens.settingsStyleThumbnailLineHeight * scale)
                }
            }
            .padding(inset)
            Spacer(minLength: 0)
        }
        .frame(width: size.width, height: size.height)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

extension AppearanceMode {
    /// The real panel's selection, from the same tokens: a neutral plate behind
    /// an icon or a List row, an accent plate behind a preview.
    @MainActor
    var miniatureSelectionFill: Color {
        let previews = capturesWindowPreviews
        // the tokens add an alpha to a system colour, which fixes it to the
        // current appearance, so they are read again in the view's own
        return Color(
            nsColor: NSColor(name: nil) { appearance in
                var fill = NSColor.clear
                appearance.performAsCurrentDrawingAppearance {
                    fill = previews ? DesignTokens.previewSelectionFill : DesignTokens.iconSelectionFill
                }
                return fill
            })
    }
}
