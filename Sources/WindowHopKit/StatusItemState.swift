import Foundation

/// What the optional menu bar item shows about WindowHop's operation, derived
/// from existing owners (`Preferences.switcherEnabled` and the Accessibility
/// grant) — never stored. Each state has its own symbol shape, so it reads
/// without color, and its own accessibility label.
public enum StatusItemState: Equatable, CaseIterable, Sendable {
    case active
    case paused
    case accessibilityRequired

    /// Missing Accessibility wins over paused: enabling the switcher cannot
    /// help until access is granted.
    public static func resolve(switcherEnabled: Bool, accessibilityGranted: Bool) -> StatusItemState {
        if !accessibilityGranted { return .accessibilityRequired }
        return switcherEnabled ? .active : .paused
    }

    /// The app icon's two windows as a template image in `Support/Assets.xcassets`:
    /// the front window is lit, unlit while paused, or holds an exclamation mark.
    public var glyphName: String {
        switch self {
        case .active: return "MenuBarGlyph"
        case .paused: return "MenuBarGlyphPaused"
        case .accessibilityRequired: return "MenuBarGlyphAttention"
        }
    }

    /// The template SF Symbol a development build shows, which has no asset
    /// catalog; the states differ by shape, never by color.
    public var symbolName: String {
        switch self {
        case .active: return "rectangle.on.rectangle"
        case .paused: return "rectangle.on.rectangle.slash"
        case .accessibilityRequired: return "exclamationmark.triangle"
        }
    }

    /// The item's accessibility label carries the state, not only the app name.
    public var accessibilityLabel: String {
        switch self {
        case .active: return "WindowHop"
        case .paused: return String(localized: "WindowHop, paused")
        case .accessibilityRequired: return String(localized: "WindowHop, Accessibility access needed")
        }
    }

    /// The disabled problem row at the top of the menu, only while something
    /// needs the person; paused shows as the unchecked toggle instead (#162).
    public var statusText: String? {
        switch self {
        case .active, .paused: return nil
        case .accessibilityRequired: return String(localized: "Accessibility access is off")
        }
    }

    /// The on/off item's one stable title, naming the recorded switch
    /// shortcut; its checkmark, not its title, shows the state (#162, owner D6 A).
    public static func toggleTitle(shortcut: ShortcutSpec) -> String {
        String(localized: "Switch Windows with \(shortcut.displayName)")
    }

    /// Whether the menu offers the Accessibility setup recovery command.
    public var offersAccessibilitySetup: Bool { self == .accessibilityRequired }
}
