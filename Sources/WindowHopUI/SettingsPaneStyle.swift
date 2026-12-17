import AppKit
import SwiftUI

/// The layout every Settings pane shares.
extension View {
    /// The grouped form every pane is. It fills the pane's fixed size
    /// (`SettingsPaneSize`), starts at the top and scrolls when it is longer.
    func settingsPane() -> some View {
        formStyle(.grouped)
    }

    /// Secondary, callout-sized explanatory text: footers and inline notes.
    func settingsNote() -> some View {
        font(.callout).foregroundStyle(.secondary)
    }
}

/// The one size of every Settings pane (#203).
enum SettingsPaneSize {
    /// The fixed size, or shorter on a display where the window, with its title
    /// bar and toolbar, would not fit. Without a display, the fixed size.
    static func fitting(usableHeight: CGFloat?) -> CGSize {
        let available = usableHeight.map { $0 - DesignTokens.settingsWindowChromeAllowance }
        let height = min(DesignTokens.settingsPaneHeight, available ?? DesignTokens.settingsPaneHeight)
        return CGSize(
            width: DesignTokens.settingsPaneWidth, height: max(height, DesignTokens.settingsPaneMinimumHeight))
    }
}
