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

    /// Template SF Symbol; the states differ by shape, never by color.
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

    /// Template glyph in the app's asset catalog, drawn by `scripts/make-icon.swift`
    /// from the app icon's two-window mark (#162). `symbolName` stays the fallback
    /// for a build without the catalog.
    public var glyphName: String {
        switch self {
        case .active: return "MenuBarGlyph"
        case .paused: return "MenuBarGlyphPaused"
        case .accessibilityRequired: return "MenuBarGlyphAttention"
        }
    }

    /// The problem row at the top of the menu: shown only while something needs
    /// the person. Paused is no problem; the unchecked toggle shows it (#162).
    public var statusText: String? {
        switch self {
        case .active, .paused: return nil
        case .accessibilityRequired: return String(localized: "Accessibility access is off")
        }
    }

    /// The on/off item's one stable title, checked while switching is on, never
    /// swapped between Enable and Disable. It names the recorded Open WindowHop
    /// shortcut, so a custom chord shows in it (owner decisions D5 A and D6 A, #162).
    public static func toggleTitle(persistentShortcut: PersistentShortcut?) -> String {
        guard let persistentShortcut else { return String(localized: "Switch Windows") }
        return String(
            localized: "Switch Windows with \(persistentShortcut.displayString)",
            comment: "The placeholder is the recorded Open WindowHop shortcut, such as ⌥⇥.")
    }

    /// Whether the menu offers the Accessibility setup recovery command.
    public var offersAccessibilitySetup: Bool { self == .accessibilityRequired }
}
