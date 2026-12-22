/// What one key types into the search of an open session (#208). The event tap decides
/// from these values alone: the keyboard layout may be read on the main thread only.
public struct TypingKey: Equatable, Sendable {
    /// Empty for a dead key, such as ´: it types nothing, and since accents do not
    /// count in a search, the letter after it is enough.
    public let plain: String
    public let shifted: String

    public init(plain: String, shifted: String) {
        self.plain = plain
        self.shifted = shifted
    }

    fileprivate var isLetter: Bool { plain.first?.isLetter == true }

    /// What the key types with `shift`, or nil when the chord is the Mac's: ⌘⇧3, 4 and 5
    /// take a screenshot of the open switcher.
    func text(shift: Bool, command: Bool) -> String? {
        if shift, command, !isLetter { return nil }
        return shift ? shifted : plain
    }

    /// Every virtual key code there is.
    private static let keyCodes: Range<UInt16> = 0..<0x80

    /// The keys that type on a layout. `translate` gives what a key types with or
    /// without Shift: nil for no text, empty for a dead key. Space is a session key
    /// of its own, so it is left out.
    public static func table(translate: (_ keyCode: UInt16, _ shift: Bool) -> String?) -> [Int64: TypingKey] {
        var table: [Int64: TypingKey] = [:]
        for code in keyCodes where !KeyCodeNames.isSpecial(Int64(code)) {
            guard let plain = translate(code, false), isText(plain) else { continue }
            let shifted = translate(code, true).flatMap { isText($0) ? $0 : nil }
            table[Int64(code)] = TypingKey(plain: plain, shifted: shifted ?? plain)
        }
        return table
    }

    private static func isText(_ string: String) -> Bool {
        !string.unicodeScalars.contains {
            let category = $0.properties.generalCategory
            return category == .control || category == .privateUse || $0.properties.isWhitespace
        }
    }
}
