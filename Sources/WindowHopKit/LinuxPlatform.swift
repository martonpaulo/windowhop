// What the Kit uses of Apple's frameworks and Linux lacks (#191): the rules build and
// their tests run there. Nothing here is compiled on macOS.
#if !canImport(CoreGraphics)
    import Foundation

    /// CoreGraphics' modifier flags for a platform without it, so the shortcut
    /// rules build and are tested on Linux (#191). Same raw values: a stored
    /// shortcut holds them, and `PersistentShortcut` reads them back.
    public struct CGEventFlags: OptionSet, Sendable {
        public let rawValue: UInt64

        public init(rawValue: UInt64) { self.rawValue = rawValue }

        public static let maskNonCoalesced = CGEventFlags(rawValue: 0x0000_0100)
        public static let maskAlphaShift = CGEventFlags(rawValue: 0x0001_0000)
        public static let maskShift = CGEventFlags(rawValue: 0x0002_0000)
        public static let maskControl = CGEventFlags(rawValue: 0x0004_0000)
        public static let maskAlternate = CGEventFlags(rawValue: 0x0008_0000)
        public static let maskCommand = CGEventFlags(rawValue: 0x0010_0000)
        public static let maskNumericPad = CGEventFlags(rawValue: 0x0020_0000)
        public static let maskHelp = CGEventFlags(rawValue: 0x0040_0000)
        public static let maskSecondaryFn = CGEventFlags(rawValue: 0x0080_0000)
    }

    /// The event types the tap listens to, with CoreGraphics' raw values.
    public enum CGEventType: UInt32, Sendable {
        case keyDown = 10
        case keyUp = 11
        case flagsChanged = 12
    }

    extension String {
        /// Foundation on Linux has no String Catalog lookup. The app's one language is
        /// English and each key is its own English text, so the key is the value.
        init(localized text: String, comment: StaticString? = nil) { self = text }
    }
#endif
