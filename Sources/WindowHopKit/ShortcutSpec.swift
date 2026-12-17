import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// The switcher trigger: a hold-modifier plus the Tab key.
/// The session stays alive while the hold-modifier is down; adding Shift reverses direction.
/// Only modifier+Tab chords are offered because the hold-to-cycle, release-to-activate
/// interaction requires a held modifier distinct from Shift.
public enum ShortcutSpec: String, CaseIterable, Identifiable, Sendable {
    case commandTab
    case optionTab
    case controlTab

    public var id: String { rawValue }

    public var holdModifier: CGEventFlags {
        switch self {
        case .commandTab: return .maskCommand
        case .optionTab: return .maskAlternate
        case .controlTab: return .maskControl
        }
    }

    public var displayName: String {
        ShortcutFormatter.chord(modifiers: holdModifier, keyCode: KeyCode.tab)
    }
}

/// Virtual key codes used by the event tap (from Carbon's Events.h, stable since classic Mac OS).
public enum KeyCode {
    public static let tab: Int64 = 48
    public static let space: Int64 = 49
    public static let returnKey: Int64 = 36
    public static let keypadEnter: Int64 = 76
    public static let escape: Int64 = 53
    public static let delete: Int64 = 51
    public static let forwardDelete: Int64 = 117
    public static let leftArrow: Int64 = 123
    public static let rightArrow: Int64 = 124
    public static let downArrow: Int64 = 125
    public static let upArrow: Int64 = 126
    public static let comma: Int64 = 43
    /// The key macOS binds ⌘` to (kVK_ANSI_Grave) on every layout, labelled by the
    /// current input source. Never kVK_ISO_Section (10): on Apple ISO keyboards that
    /// is the key above Tab, but native ⌘` stays on code 50 there, left of Z (#135).
    public static let grave: Int64 = 50
}
