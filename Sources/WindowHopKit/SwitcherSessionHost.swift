import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// One entry of an open session.
public protocol SwitcherEntry {
    var id: AnyHashable { get }
    /// The tile's letter while a revealed session shows it (#139).
    var shortcut: WindowShortcut? { get set }
    /// Whether a window stands behind it that a preview can be taken of.
    var hasWindow: Bool { get }
    /// The two names a search finds it by (#208).
    var displayTitle: String { get }
    var appName: String { get }
}

/// The search the panels show above the entries it found (#208).
public struct ShownSearch: Equatable, Sendable {
    /// Never empty: with nothing typed there is no search to show.
    public let text: String
    /// How many entries the session has, found or not. The panels keep room for all of
    /// them, so the next letter never resizes them.
    public let listedCount: Int

    public init(text: String, listedCount: Int) {
        self.text = text
        self.listedCount = listedCount
    }
}

/// What a session tells the keys it owns; the event tap in the app.
@MainActor
public protocol SwitcherKeys: AnyObject {
    var mode: TapMode { get set }
    var windowShortcutKeyCodes: Set<Int64> { get set }
    /// The modifier that makes a letter pick its tile (#208).
    var windowShortcutModifier: CGEventFlags { get }
    /// The modifier whose release ends the held session.
    var sessionHoldModifier: CGEventFlags { get }
    func sessionWasHeard()
    func sessionOpened(_ mode: TapMode)
    func sessionEnded(isEnabled: Bool)
    func beginAppTabsSession() -> Bool
}

/// A scheduled call that can be taken back.
@MainActor
public protocol SwitcherTimer: AnyObject {
    func invalidate()
}

/// The Mac around a `SwitcherSession` (#191): the windows, the panels, the
/// previews, the dialogs and the clock. The app's `SwitcherController` is the one
/// real host; a test hosts a session with plain values, so the steps of a session
/// run on Linux.
@MainActor
public protocol SwitcherSessionHost: AnyObject {
    associatedtype Entry: SwitcherEntry
    associatedtype Keys: SwitcherKeys

    var keys: Keys { get }

    // MARK: Windows

    /// The shown windows in `scope`. `correctsOrder` first takes the order from the
    /// screen, once, when a session starts (`FrontOrder`).
    func entries(in scope: SwitcherScope, correctsOrder: Bool) -> [Entry]
    /// Whether the window behind `entry` still exists.
    func isTracked(_ entry: Entry) -> Bool
    /// See `SwitcherList.survivesLocationRefresh`.
    func survivesLocationRefresh(_ entry: Entry) -> Bool
    /// A session opened: checks in the background what notifications can miss.
    func checkWindows(of entries: [Entry], readsTabGroups: Bool)
    var frontmostProcessID: pid_t? { get }
    /// The process that owns the window behind `entry`.
    func processID(of entry: Entry) -> pid_t?
    /// Reads the tabs of `entries`' windows, off the main thread, and answers with
    /// one entry per tab and the one to select.
    func readTabs(of entries: [Entry], completion: @escaping @MainActor ([Entry], Int) -> Void)

    // MARK: Panels

    /// Builds and shows the panels; returns how many entries fit in one row.
    func showPanels(
        _ entries: [Entry], selectedIndex: Int, search: ShownSearch?, isPersistent: Bool, scope: SwitcherScope
    ) -> Int
    /// Redraws the shown panels; returns how many entries fit in one row.
    func updatePanels(_ entries: [Entry], selectedIndex: Int, search: ShownSearch?) -> Int
    func selectInPanels(_ index: Int)
    func hidePanels()
    /// Shows the hidden panels again, after a close question.
    func presentPanelsAgain()
    /// Drops the images the hidden panels hold.
    func releasePanels()

    // MARK: Previews

    func beginPreviews(of entries: [Entry])
    func extendPreviews(to entries: [Entry])
    func endPreviews()
    /// Shows the enlarged preview of `entry` if one is ready, and asks for a sharp one.
    func expandPreview(of entry: Entry)
    func cancelExpandedPreview()
    func hideExpandedPreview()

    // MARK: Actions

    func activate(_ entry: Entry)
    /// Calls `action` once every action asked for before has reached its app.
    func afterPendingActions(_ action: @escaping @MainActor @Sendable () -> Void)
    /// Asks whether to close `entry`, and does what the person chose. Returns when
    /// the question is answered.
    func askToClose(_ entry: Entry)
    func showSettings()
    /// Starts or stops telling the session about clicks outside the panels.
    func watchOutsideClicks(_ isOn: Bool)
    func isPressed(_ modifier: CGEventFlags) -> Bool
    /// Seconds on a clock that never goes back.
    var now: TimeInterval { get }
    func schedule(
        after delay: TimeInterval, repeats: Bool, _ action: @escaping @MainActor () -> Void
    ) -> any SwitcherTimer
    /// One debug line with no user content.
    func trace(_ message: @autoclosure () -> String)
}
