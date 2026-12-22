import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// How to switch windows with the shortcuts configured right now. Settings
/// shows the status line at the top of General, a one-line hint under each
/// shortcut, and the session keys as a table in Shortcuts. Every key label
/// comes from `ShortcutFormatter`, so a changed shortcut changes the copy with
/// it.
///
/// Intentionally non-configurable: it is explanatory copy derived from
/// existing preferences, with no state of its own.
public struct SwitchingGuide: Equatable, Sendable {
    /// One phrase, visible and spoken. The spoken form names keys in words
    /// ("Command", "Escape") because VoiceOver reads glyphs inconsistently.
    public struct Phrase: Equatable, Sendable {
        public let display: String
        public let spoken: String
    }

    /// One action a session understands, with the keys that perform it, each
    /// drawn as its own key cap.
    public struct KeyRow: Equatable, Sendable, Identifiable {
        public let action: String
        public let keys: [Phrase]

        public var id: String { action }

        /// The row for VoiceOver: the action, then its keys in words.
        public var spoken: String {
            let keyNames = keys.map(\.spoken).joined(separator: String(localized: " or "))
            return String(
                localized: "\(action): \(keyNames)",
                comment: "An action in the switcher, then the keys that perform it.")
        }
    }

    /// Whether WindowHop is switching windows, and with which chord.
    public let status: Phrase
    /// Under the switcher shortcut: how the held session works.
    public let heldHint: Phrase
    /// Under Open WindowHop: how the persistent session works, or that it has
    /// no shortcut yet.
    public let persistentHint: Phrase
    /// Under the current-app shortcut: how its held session works, or that
    /// native ⌘` keeps working while it is Off (#138).
    public let currentAppHint: Phrase
    /// Under the tabs list's recorder: how it works, or that it has no
    /// shortcut yet (#192).
    public let appTabsHint: Phrase
    /// Under the session keys while the current-app shortcut is on; nil when Off.
    public let currentAppKeysNote: Phrase?
    /// The keys that work in either session, one row per action. They describe
    /// the configured shortcuts whether or not WindowHop is enabled.
    public let sessionKeys: [KeyRow]

    public init(
        switcherShortcut: ShortcutSpec,
        persistentShortcut: PersistentShortcut?,
        currentAppShortcut: CurrentAppShortcut?,
        appTabsShortcut: PersistentShortcut? = nil,
        enabled: Bool
    ) {
        status =
            enabled
            ? Self.enabledStatus(switcherShortcut)
            : Self.disabledStatus
        heldHint = Self.heldHint(switcherShortcut)
        persistentHint = Self.persistentHint(
            persistentShortcut,
            unassigned: String(localized: "No shortcut. Record one to open the switcher without holding a key."))
        appTabsHint = Self.persistentHint(
            appTabsShortcut,
            unassigned: String(localized: "No shortcut. Record one to open the list of tabs."))
        currentAppHint = Self.currentAppHint(currentAppShortcut)
        currentAppKeysNote = Self.currentAppKeysNote(currentAppShortcut)
        sessionKeys = Self.sessionKeyRows()
    }

    /// The native app switcher's chord, which WindowHop hands back when it is
    /// off or not running.
    public static let nativeSwitcherChord = Phrase(
        display: ShortcutFormatter.chord(modifiers: .maskCommand, keyCode: KeyCode.tab),
        spoken: ShortcutFormatter.spokenChord(modifiers: .maskCommand, keyCode: KeyCode.tab))

    // MARK: - Phrases

    private static func enabledStatus(_ spec: ShortcutSpec) -> Phrase {
        let chord = Phrase(
            display: ShortcutFormatter.chord(modifiers: spec.holdModifier, keyCode: KeyCode.tab),
            spoken: ShortcutFormatter.spokenChord(modifiers: spec.holdModifier, keyCode: KeyCode.tab))
        func sentence(_ chord: String) -> String {
            String(
                localized: "On. \(chord) switches windows.",
                comment: "The placeholder is the switcher shortcut, such as ⌘⇥.")
        }
        return Phrase(display: sentence(chord.display), spoken: sentence(chord.spoken))
    }

    private static let disabledStatus: Phrase = {
        func sentence(_ chord: String) -> String {
            String(
                localized: "Off. \(chord) opens the native app switcher.",
                comment: "The placeholder is the native app switcher shortcut, ⌘⇥.")
        }
        return Phrase(
            display: sentence(nativeSwitcherChord.display),
            spoken: sentence(nativeSwitcherChord.spoken))
    }()

    private static func heldHint(_ spec: ShortcutSpec) -> Phrase {
        phrase(key(modifiers: spec.holdModifier), key(KeyCode.tab)) { modifier, tab in
            String(
                localized: "Hold \(modifier) and press \(tab). Release \(modifier) to switch.",
                comment: "Placeholders are key names or symbols: the held modifier, Tab.")
        }
    }

    private static func persistentHint(_ shortcut: PersistentShortcut?, unassigned: String) -> Phrase {
        guard shortcut != nil else {
            return Phrase(display: unassigned, spoken: unassigned)
        }
        return phrase(key(KeyCode.returnKey), key(KeyCode.space)) { returnKey, space in
            String(
                localized: "Stays open without holding a key. \(returnKey) or \(space) switches.",
                comment: "Placeholders are key names or symbols: Return, Space.")
        }
    }

    private static func currentAppHint(_ shortcut: CurrentAppShortcut?) -> Phrase {
        guard let shortcut else {
            let native = chord(.maskCommand, KeyCode.grave)
            return phrase(native, native) { chord, _ in
                String(
                    localized: "Off. \(chord) works as in macOS.",
                    comment: "The placeholder is the native next-window shortcut, ⌘`.")
            }
        }
        return phrase(key(modifiers: shortcut.holdModifier), key(KeyCode.grave)) { modifier, grave in
            String(
                localized:
                    "Hold \(modifier) and press the \(grave) key to step through the current app's windows. Release \(modifier) to switch.",
                comment: "Placeholders are key names or symbols: the held modifier, the key above Tab.")
        }
    }

    /// Under the session keys while the current-app shortcut is on: in that
    /// session `` ` `` is the trigger key, so it goes forward, not back (#138).
    private static func currentAppKeysNote(_ shortcut: CurrentAppShortcut?) -> Phrase? {
        guard shortcut != nil else { return nil }
        return phrase(key(KeyCode.grave), chord(.maskShift, KeyCode.grave)) { grave, shiftGrave in
            String(
                localized:
                    "In the current app's windows, \(grave) goes to the next window and \(shiftGrave) to the previous one.",
                comment: "Placeholders are key names or symbols: the key above Tab, then Shift plus it.")
        }
    }

    /// One sentence built twice from two keys: with their symbols for display,
    /// with their names for VoiceOver.
    private static func phrase(
        _ first: Phrase, _ second: Phrase, _ sentence: (String, String) -> String
    ) -> Phrase {
        Phrase(
            display: sentence(first.display, second.display),
            spoken: sentence(first.spoken, second.spoken))
    }

    /// Mirrors the session keys `EventTap.sessionEvent` maps. Space is left out:
    /// it switches only in the persistent session, and its hint says so. Built
    /// on every call, because ⌘, is labelled by the current keyboard layout.
    private static func sessionKeyRows() -> [KeyRow] {
        [
            KeyRow(
                action: String(localized: "Next window"),
                keys: [key(KeyCode.tab), key(KeyCode.rightArrow)]),
            KeyRow(
                action: String(localized: "Previous window"),
                keys: [chord(.maskShift, KeyCode.tab), key(KeyCode.grave), key(KeyCode.leftArrow)]),
            KeyRow(
                action: String(localized: "Switch to the selected window"),
                keys: [key(KeyCode.returnKey)]),
            KeyRow(
                action: String(localized: "Switch to a window by its letter"),
                keys: [letterOnTile]),
            KeyRow(
                action: String(localized: "Find a window by its title or app"),
                keys: [typing]),
            KeyRow(
                action: String(localized: "Close the selected window…"),
                keys: [key(KeyCode.delete)]),
            KeyRow(
                action: String(localized: "Open Settings"),
                keys: [chord(.maskCommand, KeyCode.comma)]),
            KeyRow(
                action: String(localized: "Cancel"),
                keys: [key(KeyCode.escape)]),
        ]
    }

    /// The key cap that stands for every tile's own letter (#139). Option, because a
    /// letter alone types (#208); a session held with another key shows its own chord.
    private static var letterOnTile: Phrase {
        phrase(key(modifiers: .maskAlternate), key(modifiers: [])) { option, _ in
            String(
                localized: "\(option) and the letter on its tile",
                comment: "The placeholder is the Option key; the letter is shown on each switcher tile.")
        }
    }

    /// The key cap that stands for typing any text (#208).
    private static var typing: Phrase {
        let text = String(localized: "Type part of it", comment: "A part of the window's title or app name.")
        return Phrase(display: text, spoken: text)
    }

    private static func key(_ keyCode: Int64) -> Phrase {
        Phrase(
            display: ShortcutFormatter.keySymbol(for: keyCode),
            spoken: ShortcutFormatter.spokenKeyName(for: keyCode))
    }

    private static func chord(_ modifiers: CGEventFlags, _ keyCode: Int64) -> Phrase {
        Phrase(
            display: ShortcutFormatter.chord(modifiers: modifiers, keyCode: keyCode),
            spoken: ShortcutFormatter.spokenChord(modifiers: modifiers, keyCode: keyCode))
    }

    private static func key(modifiers: CGEventFlags) -> Phrase {
        Phrase(
            display: ShortcutFormatter.modifierSymbols(modifiers),
            spoken: ShortcutFormatter.spokenModifiers(modifiers))
    }
}
