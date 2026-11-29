import AppKit
import SwiftUI

/// The layout every Settings pane shares.
extension View {
    /// Every pane is one fixed width and as tall as its content, which the
    /// hosting controller turns into the window size. A pane taller than the
    /// display stops at the display's usable height and scrolls.
    func settingsPane() -> some View {
        formStyle(.grouped)
            .frame(width: DesignTokens.settingsPaneWidth)
            .frame(maxHeight: settingsPaneMaxHeight())
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Secondary, callout-sized explanatory text: footers and inline notes.
    func settingsNote() -> some View {
        font(.callout).foregroundStyle(.secondary)
    }
}

/// The tallest pane that still leaves the window's title bar and toolbar on
/// the main display.
@MainActor
private func settingsPaneMaxHeight() -> CGFloat {
    let usable = NSScreen.main?.visibleFrame.height ?? DesignTokens.settingsPaneFallbackDisplayHeight
    return max(usable - DesignTokens.settingsWindowChromeAllowance, DesignTokens.settingsPaneMinimumHeight)
}
