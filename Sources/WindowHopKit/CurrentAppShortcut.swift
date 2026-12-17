import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// The current-application switcher trigger: a hold modifier plus key code 50,
/// the key macOS binds its ⌘` shortcuts to on every layout (see `KeyCode.grave`).
/// Like `ShortcutSpec`, it is a closed set because the held session needs exactly
/// one hold modifier that is not Shift; the key is fixed so that inside the
/// session `` ` `` is always the trigger key (#138).
public enum CurrentAppShortcut: String, CaseIterable, Identifiable, Sendable {
    case commandGrave
    case optionGrave
    case controlGrave

    public var id: String { rawValue }

    public var holdModifier: CGEventFlags {
        switch self {
        case .commandGrave: return .maskCommand
        case .optionGrave: return .maskAlternate
        case .controlGrave: return .maskControl
        }
    }

    public var displayName: String {
        ShortcutFormatter.chord(modifiers: holdModifier, keyCode: KeyCode.grave)
    }

    public var spokenName: String {
        ShortcutFormatter.spokenChord(modifiers: holdModifier, keyCode: KeyCode.grave)
    }
}
