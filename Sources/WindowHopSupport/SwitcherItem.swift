import AppKit
import ApplicationServices
import WindowHopKit

/// A window entry as consumed by the switcher UI: plain values plus a reference
/// for actions (activate/close). `id` is the stable identity used to match entries
/// across snapshots while the switcher is open.
public struct SwitcherItem {
    public let id: AnyHashable
    public let window: (any SwitcherWindow)?
    /// The raw window title: preview matching and AX association use this.
    public let title: String
    /// What the tile shows and speaks: the title, qualified by CollisionLabel when
    /// same-app entries would otherwise share it.
    public let displayTitle: String
    public let appName: String
    public let icon: NSImage?
    public let tabCount: Int?
    /// The tile's letter while a revealed session shows it (#139); the
    /// controller sets it, the store never does.
    public var shortcut: WindowShortcut?
    /// The tab button this entry selects in `window`; only the tabs list sets
    /// it (#192). The switcher's entries are windows.
    public var tab: AXUIElement?
    /// False in the tabs list, where closing would act on the whole window.
    public var isClosable = true

    public init(
        id: AnyHashable, window: (any SwitcherWindow)?, title: String,
        displayTitle: String? = nil,
        appName: String, icon: NSImage?, tabCount: Int?
    ) {
        self.id = id
        self.window = window
        self.title = title
        self.displayTitle = displayTitle ?? title
        self.appName = appName
        self.icon = icon
        self.tabCount = tabCount
    }
}

extension SwitcherItem: SwitcherEntry {
    public var hasWindow: Bool { window != nil }
}

extension Timer: SwitcherTimer {}

/// The window an entry stands for, as the capture module needs to find it. The
/// accessibility module's `TrackedWindow` is the one implementation.
@MainActor
public protocol SwitcherWindow: AnyObject {
    /// WindowHop's own Settings window; nil for another app's window.
    var nativeWindow: NSWindow? { get }
    /// The owning app; nil for WindowHop's own window.
    var appProcessID: pid_t? { get }
    var frame: CGRect? { get }
}
