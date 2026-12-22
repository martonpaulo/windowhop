import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// A one-letter key that selects one tile while a switcher session is shown
/// (#139). `keyCode` is the physical key the tap matches; `label` is the chord its
/// tile shows, such as ⌥J: the modifier that keeps a letter from typing (#208), and
/// what the current keyboard layout types on the key.
public struct WindowShortcut: Equatable, Sendable {
    public let keyCode: Int64
    public let label: String

    public init(keyCode: Int64, label: String) {
        self.keyCode = keyCode
        self.label = label
    }
}

/// Which keys can select a window, in the order tiles receive them.
public enum WindowShortcutAllocator {
    /// The 26 ANSI letter positions, right hand first so a held ⌘ stays under
    /// the left: J K L U I O P M N, then H Y T G B V C X Z, then A S D F R E W Q.
    public static let preferredKeyCodes: [Int64] = [
        38, 40, 37, 32, 34, 31, 35, 46, 45,
        4, 16, 17, 5, 11, 9, 8, 7, 6,
        0, 1, 2, 3, 15, 14, 13, 12,
    ]

    /// ⌘Q, ⌘W and ⌘H are reflex chords on macOS, also with ⌥, so a reflex press must never
    /// select a window. Excluded both by what the key types and by its ANSI
    /// position (Q 12, W 13, H 4): on AZERTY the key typing Q is code 0, and on
    /// layouts whose ⌘ table follows QWERTY positions ⌘ + code 12 is still ⌘Q.
    static let reflexLabels: Set<String> = ["Q", "W", "H"]
    static let reflexKeyCodes: Set<Int64> = [12, 13, 4]

    /// The keys a session can hand out under `labels`: each key that types one
    /// letter, minus the reflex keys and `excluded`, in preference order.
    public static func availableKeys(
        labels: KeyLabelSource = ShortcutFormatter.keyLabels,
        excluding excluded: Set<Int64> = [],
        modifier: CGEventFlags = []
    ) -> [WindowShortcut] {
        preferredKeyCodes.compactMap { keyCode in
            guard !excluded.contains(keyCode), !reflexKeyCodes.contains(keyCode),
                let typed = ShortcutFormatter.printableCharacter(for: keyCode, using: labels),
                typed.first?.isLetter == true
            else { return nil }
            let label = ShortcutFormatter.keySymbol(for: keyCode, using: labels)
            guard !reflexLabels.contains(label) else { return nil }
            return WindowShortcut(keyCode: keyCode, label: ShortcutFormatter.modifierSymbols(modifier) + label)
        }
    }
}

/// The letters of one switcher session. Tiles are served in list order, so the
/// result is deterministic. A window keeps its letter for the whole session; a
/// new window takes the first key no window has held in this session, and a key
/// a closed window released is reused only once the unused keys run out, so a
/// letter the user just read never moves to another window while others remain.
/// With more tiles than keys, the remaining tiles get none.
public struct WindowShortcutSession<ID: Hashable> {
    public let keys: [WindowShortcut]
    private var assigned: [ID: WindowShortcut] = [:]
    private var used: Set<Int64> = []

    public init(keys: [WindowShortcut]) {
        self.keys = keys
    }

    public mutating func assign(_ ids: [ID]) -> [ID: WindowShortcut] {
        let live = Set(ids)
        assigned = assigned.filter { live.contains($0.key) }
        var taken = Set(assigned.values.map(\.keyCode))
        for id in ids where assigned[id] == nil {
            let free = keys.filter { !taken.contains($0.keyCode) }
            guard let key = free.first(where: { !used.contains($0.keyCode) }) ?? free.first else { break }
            assigned[id] = key
            taken.insert(key.keyCode)
            used.insert(key.keyCode)
        }
        return assigned
    }
}
