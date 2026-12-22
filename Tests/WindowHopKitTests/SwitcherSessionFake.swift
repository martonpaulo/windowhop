import Foundation

@testable import WindowHopKit

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

struct FakeEntry: SwitcherEntry {
    let name: String
    var shortcut: WindowShortcut?
    var hasWindow = true
    var id: AnyHashable { name }
    var displayTitle: String { name }
    var appName: String { "App of \(name.prefix(1))" }

    init(_ name: String) { self.name = name }
}

@MainActor
final class FakeKeys: SwitcherKeys {
    var mode = TapMode.watching
    var windowShortcutKeyCodes: Set<Int64> = []
    var windowShortcutModifier = CGEventFlags.maskAlternate
    var sessionHoldModifier = CGEventFlags.maskCommand
    var beginsAppTabs = true

    func sessionWasHeard() {}
    func sessionOpened(_ mode: TapMode) { self.mode = mode }
    func sessionEnded(isEnabled: Bool) { mode = isEnabled ? .watching : .off }
    func beginAppTabsSession() -> Bool { beginsAppTabs }
}

@MainActor
final class FakeTimer: SwitcherTimer {
    let delay: TimeInterval
    private let repeats: Bool
    private let action: @MainActor () -> Void
    private(set) var isValid = true

    init(delay: TimeInterval, repeats: Bool, action: @escaping @MainActor () -> Void) {
        self.delay = delay
        self.repeats = repeats
        self.action = action
    }

    func invalidate() { isValid = false }

    func fire() {
        guard isValid else { return }
        if !repeats { isValid = false }
        action()
    }
}

/// A Mac of plain values around one session: a test changes them and reads `calls`.
@MainActor
final class FakeHost: SwitcherSessionHost {
    let keys = FakeKeys()
    var windows: [String] = []
    /// Windows that are tracked but absent from the list, as while a Space changes.
    var offList: Set<String> = []
    var frontmostProcessID: pid_t? = 7
    var modifierIsDown = true
    var now: TimeInterval = 100
    var processes: [String: pid_t] = [:]
    var columns = 4
    /// What the person does while the close question is open.
    var whileAsking: () -> Void = {}
    private(set) var calls: [String] = []
    private(set) var shown: [String] = []
    private(set) var search: ShownSearch?
    private(set) var scopes: [SwitcherScope] = []
    private(set) var watchesClicks = false
    private(set) var timers: [FakeTimer] = []
    private var pending: [@MainActor @Sendable () -> Void] = []
    private var tabs: (@MainActor ([FakeEntry], Int) -> Void)?

    var liveTimers: [FakeTimer] { timers.filter(\.isValid) }

    func fireTimer(after delay: TimeInterval) {
        for timer in liveTimers where timer.delay == delay { timer.fire() }
    }

    func runPendingActions() {
        let actions = pending
        pending = []
        for action in actions { action() }
    }

    func answerTabs(_ names: [String], selecting index: Int) {
        tabs?(names.map(FakeEntry.init), index)
        tabs = nil
    }

    func entries(in scope: SwitcherScope, correctsOrder: Bool) -> [FakeEntry] {
        scopes.append(scope)
        return windows.filter { !offList.contains($0) }.map(FakeEntry.init)
    }
    func isTracked(_ entry: FakeEntry) -> Bool {
        windows.contains(entry.name) || windows.contains(String(entry.name.prefix(1)))
    }
    func survivesLocationRefresh(_ entry: FakeEntry) -> Bool { offList.contains(entry.name) }
    func checkWindows(of entries: [FakeEntry], readsTabGroups: Bool) {}
    func processID(of entry: FakeEntry) -> pid_t? { processes[entry.name] }
    func readTabs(of entries: [FakeEntry], completion: @escaping @MainActor ([FakeEntry], Int) -> Void) {
        tabs = completion
    }

    func showPanels(
        _ entries: [FakeEntry], selectedIndex: Int, search: ShownSearch?, isPersistent: Bool, scope: SwitcherScope
    ) -> Int {
        shown = entries.map(\.name)
        self.search = search
        calls.append("show \(selectedIndex)")
        return columns
    }
    func updatePanels(_ entries: [FakeEntry], selectedIndex: Int, search: ShownSearch?) -> Int {
        shown = entries.map(\.name)
        self.search = search
        calls.append("update \(selectedIndex)")
        return columns
    }
    func selectInPanels(_ index: Int) { calls.append("select \(index)") }
    func hidePanels() { calls.append("hide") }
    func presentPanelsAgain() { calls.append("again") }
    func releasePanels() { shown = [] }

    func beginPreviews(of entries: [FakeEntry]) { calls.append("previews \(names(entries))") }
    func extendPreviews(to entries: [FakeEntry]) { calls.append("more previews \(names(entries))") }
    func endPreviews() { calls.append("end previews") }
    func expandPreview(of entry: FakeEntry) { calls.append("expand \(entry.name)") }
    func cancelExpandedPreview() {}
    func hideExpandedPreview() {}

    func activate(_ entry: FakeEntry) { calls.append("activate \(entry.name)") }
    func afterPendingActions(_ action: @escaping @MainActor @Sendable () -> Void) { pending.append(action) }
    func askToClose(_ entry: FakeEntry) {
        calls.append("ask \(entry.name)")
        whileAsking()
    }
    func showSettings() { calls.append("settings") }
    func watchOutsideClicks(_ isOn: Bool) { watchesClicks = isOn }
    func isPressed(_ modifier: CGEventFlags) -> Bool { modifierIsDown }
    func schedule(
        after delay: TimeInterval, repeats: Bool, _ action: @escaping @MainActor () -> Void
    ) -> any SwitcherTimer {
        let timer = FakeTimer(delay: delay, repeats: repeats, action: action)
        timers.append(timer)
        return timer
    }
    func trace(_ message: @autoclosure () -> String) { _ = message() }

    private func names(_ entries: [FakeEntry]) -> String { entries.map(\.name).joined() }
}
