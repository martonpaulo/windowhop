import AppKit
import WindowHopCapture
import WindowHopKit
import WindowHopUI

extension DebugHarness {
    /// Every Settings render, in order.
    static func settingsRenders(paneNames: [String]) -> [SettingsRender] {
        let appearances = [("", NSAppearance.Name.aqua), ("-dark", .darkAqua)]
        // every pane in Light, then every pane in Dark
        var renders = appearances.flatMap { suffix, appearance in
            paneNames.indices.map {
                SettingsRender(
                    index: $0, name: paneNames[$0] + suffix, appearance: appearance, mode: nil, bound: .none)
            }
        }
        guard let appearanceIndex = paneNames.firstIndex(of: "appearance") else { return renders }
        // then Appearance with every size slider at its lower, then upper
        // bound, so each default tick shows beside the knob (#181), in App
        // Icons and then Window Previews; then Window Previews, with its
        // preview-only rows such as Thumbnail size (#140), after every other
        // render used this App Icons domain; then List, without them (#147)
        let variants: [(String, AppearanceMode?, SizeBound)] = [
            ("small", nil, .lower), ("large", nil, .upper),
            ("previews-small", .windowPreviews, .lower), ("previews-large", .windowPreviews, .upper),
            ("previews", .windowPreviews, .none), ("list", .list, .none),
        ]
        for (name, mode, bound) in variants {
            renders += appearances.map { suffix, appearance in
                SettingsRender(
                    index: appearanceIndex, name: "appearance-\(name)" + suffix,
                    appearance: appearance, mode: mode, bound: bound)
            }
        }
        // a pane longer than the window, at its end (#203)
        renders += appearances.map { suffix, appearance in
            SettingsRender(
                index: appearanceIndex, name: "appearance-previews-end" + suffix,
                appearance: appearance, mode: .windowPreviews, bound: .none, scrolledToEnd: true)
        }
        return renders + diagnosticsRenders(paneNames: paneNames, appearances: appearances)
    }
}

/// Where a Settings render puts the Appearance size sliders (#181): at their
/// defaults, or all at the lower or upper bound of their `PointSetting`.
enum SizeBound {
    case none, lower, upper

    @MainActor
    func apply(to preferences: Preferences) {
        func value(_ setting: PointSetting, _ fallback: Double) -> Double {
            switch self {
            case .none: fallback
            case .lower: setting.range.lowerBound
            case .upper: setting.range.upperBound
            }
        }
        preferences.iconSize = value(.iconSize, Preferences.Defaults.iconSize)
        preferences.thumbnailWidth = value(.thumbnailWidth, Preferences.Defaults.thumbnailWidth)
        preferences.panelPadding = value(.panelPadding, Preferences.Defaults.panelPadding)
        preferences.previewBadgeSize = value(.previewBadgeSize, Preferences.Defaults.previewBadgeSize)
    }
}

/// One Settings render: the pane, the file name, the appearance, and the
/// Appearance style and slider bound it sets first, if any.
struct SettingsRender {
    let index: Int
    let name: String
    let appearance: NSAppearance.Name
    let mode: AppearanceMode?
    let bound: SizeBound
    /// The Diagnostics rows to show first, if any (#157).
    var diagnostics: [AppDiagnostics]? = nil
    var scrolledToEnd = false
}

extension NSView {
    /// Scrolls the first scroll view in this view to the end of its content.
    func scrollToEnd() {
        if let scrollView = self as? NSScrollView, let document = scrollView.documentView {
            let clip = scrollView.contentView
            let end = document.isFlipped ? document.frame.maxY - clip.bounds.height : document.frame.minY
            clip.scroll(to: CGPoint(x: clip.bounds.minX, y: end))
            scrollView.reflectScrolledClipView(clip)
            scrollView.layoutSubtreeIfNeeded()
            return
        }
        for subview in subviews { subview.scrollToEnd() }
    }
}
