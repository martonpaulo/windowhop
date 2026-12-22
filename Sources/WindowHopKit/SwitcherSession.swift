import Foundation

/// One switcher session from the first key to the chosen window (#191): the input
/// events feed the pure `SwitcherState`, and each command becomes calls on the
/// host. It owns what belongs to a session: the list, the timers, the letters and
/// the enlarged preview's target.
@MainActor
public final class SwitcherSession<Host: SwitcherSessionHost> {
    public typealias Entry = Host.Entry

    /// While held, how often the modifier is checked, for a release that was missed.
    static var modifierCheckInterval: TimeInterval { 0.5 }

    private unowned let host: Host
    private let preferences: Preferences

    private var state = SwitcherState()
    /// The session list: seeded at the start and kept in that order. Changes remove
    /// or refresh entries in place and append windows that appeared, but never
    /// reorder (`SessionListReconciler`).
    private var listed: [Entry] = []
    /// What the panels show: the session list, or what the search finds in it (#208).
    public private(set) var entries: [Entry] = []
    private var search = WindowSearch()
    /// The selection when the first letter was typed, for when the text is gone again.
    private var selectionBeforeSearch: AnyHashable?
    private var expandedPreview = ExpandedPreviewSession<AnyHashable>()
    private var expandedPreviewTimer: (any SwitcherTimer)?
    private var modifierCheck: (any SwitcherTimer)?
    /// The pending reveal of a held session that is still inside its reveal delay.
    private var revealTimer: (any SwitcherTimer)?
    /// False from the start until the panels are drawn. Before that, panel and
    /// capture work is skipped, so a quick tap never draws or announces anything.
    private var isRevealed = false
    /// The letters of the revealed session (#139); nil before the reveal.
    private var windowShortcuts: WindowShortcutSession<AnyHashable>?
    private var isEnabled = false
    /// The latest switch to a window, for a press that follows it closely.
    private var pendingSwitch: PendingSwitch<AnyHashable>?
    /// True while the tabs of the app in front are being read (#192), so a repeated
    /// press starts one read only.
    private var isReadingAppTabs = false

    public init(host: Host, preferences: Preferences) {
        self.host = host
        self.preferences = preferences
    }

    public var isActive: Bool { state.isActive }

    /// WindowHop started or stopped intercepting. Stopping ends a session in every
    /// phase: Escape belongs to the dialog while a close question is open.
    public func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        if !enabled { perform(state.teardown()) }
    }

    // MARK: - Input

    public func handle(_ event: SwitcherInputEvent) {
        switch event {
        case .trigger, .triggerCurrentApp, .openPersistent: host.keys.sessionWasHeard()
        default: break
        }
        switch event {
        case .trigger(let backward):
            start(in: .allWindows) { $0.trigger(backward: backward, itemCount: $1) }
        case .triggerCurrentApp(let backward):
            startCurrentApp(backward: backward)
        case .openPersistent:
            guard !state.isActive else { break }
            start(in: .allWindows) { $0.openPersistent(itemCount: $1) }
        case .openAppTabs:
            readAppTabs()
        case .step(let backward, let isRepeat):
            perform(state.step(backward: backward, isRepeat: isRepeat))
        case .modifierReleased:
            perform(state.modifierReleased())
        case .escape:
            perform(state.escape())
        case .returnKey:
            perform(state.returnKey())
        case .spaceKey:
            perform(state.spaceKey())
        case .arrow(let direction):
            perform(state.arrow(direction))
        case .deleteKey:
            perform(state.deleteKey())
        case .openSettings:
            openSettings()
        case .windowShortcut(let keyCode):
            // an unknown code (a tile that went away or that the search hides) is a
            // consumed no-op
            if let index = entries.firstIndex(where: { $0.shortcut?.keyCode == keyCode }) {
                perform(state.shortcutPressed(index: index))
            }
        case .search(let search):
            searchChanged(to: search)
        }
    }

    public func entryClicked(_ index: Int) { perform(state.itemClicked(index: index)) }
    public func closeRequested(_ index: Int) { perform(state.closeRequested(index: index)) }
    public func clickedOutside() { perform(state.outsideClick()) }

    /// Ends the session without its target, then opens Settings, which becomes the
    /// next active window.
    public func openSettings() {
        let wasActive = state.isActive
        end()
        if wasActive {
            host.afterPendingActions { [weak host] in host?.showSettings() }
        } else {
            host.showSettings()
        }
    }

    /// Ends the session in any phase, with no window chosen.
    public func end() { perform(state.teardown()) }

    /// Whether a sharp preview of `id` that just arrived is the one to show. This is
    /// also how the enlarged preview opens when nothing was ready at its time.
    public func expandsPreview(of id: AnyHashable) -> Bool {
        state.isActive && expandedPreview.expandedWindowID == id
    }

    // MARK: - Start

    private func start(
        in scope: SwitcherScope, _ open: (inout SwitcherState, Int) -> SwitcherState.Command
    ) {
        // a trigger during a session is a step; it keeps the list
        if !state.isActive { list(landed(host.entries(in: scope, correctsOrder: true))) }
        perform(open(&state, entries.count))
        host.trace("session start: \(entries.count) entries, phase \(state.phase)")
        // the keys were taken at once; nothing to show after all
        if !state.isActive {
            list([])
            host.keys.sessionEnded(isEnabled: isEnabled)
        }
    }

    /// Starts a session's list, with nothing typed.
    private func list(_ entries: [Entry]) {
        listed = entries
        self.entries = entries
        search = WindowSearch()
        selectionBeforeSearch = nil
    }

    private var switchOnItsWay: PendingSwitch<AnyHashable>? {
        guard let pendingSwitch,
            pendingSwitch.isOnItsWay(frontmostProcess: host.frontmostProcessID, now: host.now)
        else { return nil }
        return pendingSwitch
    }

    private func landed(_ entries: [Entry]) -> [Entry] {
        guard let switchOnItsWay else { return entries }
        let byID = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return switchOnItsWay.landed(in: entries.map(\.id)).compactMap { byID[$0] }
    }

    /// Opens a held session of the frontmost app's windows (#138), or steps an open
    /// session. The process is read once: the session keeps it even if another app
    /// comes to the front. With no frontmost app or no window, nothing opens.
    private func startCurrentApp(backward: Bool) {
        guard !state.isActive else {
            perform(state.step(backward: backward))
            return
        }
        // right after a switch its app is the current one, also before macOS shows it
        guard let pid = switchOnItsWay?.targetProcess ?? host.frontmostProcessID else {
            host.keys.sessionEnded(isEnabled: isEnabled)
            return
        }
        let scope = SwitcherScope.application(pid: pid)
        start(in: scope) { $0.trigger(backward: backward, itemCount: $1, scope: scope) }
    }

    /// The tabs list (#192), first half: reads the tabs of the app in front. Reading
    /// changes nothing in that app, and until it ends there is no session, so an app
    /// that does not answer delays nothing.
    private func readAppTabs() {
        guard !state.isActive, !isReadingAppTabs, let pid = host.frontmostProcessID else { return }
        let windows = host.entries(in: .applicationTabs(pid: pid), correctsOrder: false)
        guard !windows.isEmpty else { return }
        isReadingAppTabs = true
        let sessionID = state.sessionID
        host.readTabs(of: windows) { [weak self] tabs, selected in
            guard let self else { return }
            isReadingAppTabs = false
            // the list answers the press only while nothing else happened since: no
            // other session, the same app in front, the feature still on
            guard isEnabled, preferences.activeAppTabsShortcut != nil, !state.isActive,
                state.sessionID == sessionID, host.frontmostProcessID == pid
            else { return }
            let open = tabs.filter(host.isTracked)
            guard !open.isEmpty, host.keys.beginAppTabsSession() else { return }
            list(open)
            perform(
                state.openPersistent(
                    itemCount: open.count, scope: .applicationTabs(pid: pid), selecting: selected))
            host.trace("tabs list opened: \(open.count) entries")
        }
    }

    // MARK: - Commands

    private func perform(_ command: SwitcherState.Command) {
        host.trace("perform \(command), phase \(state.phase)")
        switch command {
        case .none:
            break
        case .show:
            // the session exists from here on: keys are taken and the modifier's
            // release activates, whether or not the panels are drawn yet
            host.keys.sessionOpened(tapMode)
            host.watchOutsideClicks(true)
            watchModifier()
            host.checkWindows(of: listed, readsTabGroups: !state.scope.listsTabs)
            scheduleReveal()
        case .select(let index):
            guard isRevealed else { break }
            host.selectInPanels(index)
            targetExpandedPreview(at: index)
        case .activate(let index):
            let chosen = entry(at: index).flatMap { host.isTracked($0) ? $0 : nil }
            release()
            if let chosen {
                pendingSwitch = listed.first.map {
                    PendingSwitch(
                        origin: $0.id, target: chosen.id, targetProcess: host.processID(of: chosen), time: host.now)
                }
                host.activate(chosen)
            }
        case .cancel:
            release()
        case .requestClose(let index):
            if let entry = entry(at: index) {
                askToClose(entry)
            } else {
                _ = state.confirmationFinished()
            }
        }
    }

    private var tapMode: TapMode { state.phase == .held ? .sessionHeld : .sessionSticky }

    /// A fail-safe for a missed release (unusual event order, sleep, secure input):
    /// while held, the modifier is checked. Never for a persistent session.
    private func watchModifier() {
        guard state.phase == .held, modifierCheck == nil else { return }
        modifierCheck = host.schedule(after: Self.modifierCheckInterval, repeats: true) { [weak self] in
            guard let self, state.phase == .held, !host.isPressed(host.keys.sessionHoldModifier) else { return }
            perform(state.modifierReleased())
        }
    }

    /// Gives back everything the session holds. The preview cache stays warm for the
    /// next one; the panels keep no image.
    private func release() {
        revealTimer?.invalidate()
        revealTimer = nil
        isRevealed = false
        cancelExpandedPreviewTimer()
        host.hideExpandedPreview()
        host.hidePanels()
        host.releasePanels()
        host.endPreviews()
        host.watchOutsideClicks(false)
        modifierCheck?.invalidate()
        modifierCheck = nil
        windowShortcuts = nil
        expandedPreview.reset()
        host.keys.sessionEnded(isEnabled: isEnabled)
    }

    // MARK: - Reveal

    /// Draws the panels now, or after the held session's reveal delay. Ending the
    /// session first takes the timer back, so a quick tap activates its target
    /// without a panel ever being shown.
    private func scheduleReveal() {
        guard let delay = preferences.switcherRevealDelay.delay(for: state.phase) else {
            reveal()
            return
        }
        revealTimer = host.schedule(after: delay, repeats: false) { [weak self] in self?.reveal() }
    }

    /// Uses the selection as it is now, with any step made while the reveal waited.
    private func reveal() {
        revealTimer?.invalidate()
        revealTimer = nil
        guard state.phase == .held || state.phase == .sticky, !isRevealed else { return }
        isRevealed = true
        let request = expandedPreview.begin(targetedWindowID: entry(at: state.selectedIndex)?.id)
        assignWindowShortcuts()
        state.updateColumns(
            host.showPanels(
                entries, selectedIndex: state.selectedIndex, search: shownSearch,
                isPersistent: state.phase == .sticky, scope: state.scope))
        // a tabs list shows no picture: nothing to ask for or capture (#192)
        guard !state.scope.listsTabs else { return }
        scheduleExpandedPreview(request)
        host.beginPreviews(of: listed)
    }

    // MARK: - Search

    private var shownSearch: ShownSearch? {
        search.isEmpty ? nil : ShownSearch(text: search.text, listedCount: listed.count)
    }

    /// The typed text changed (#208): the panels show what it finds, the best match
    /// selected. With the text gone, the list and the selection are as before it.
    private func searchChanged(to newSearch: WindowSearch) {
        guard state.phase == .held || state.phase == .sticky else { return }
        let selected = entry(at: state.selectedIndex)?.id
        if search.isEmpty { selectionBeforeSearch = selected }
        search = newSearch
        let best = applySearch()
        let wanted = newSearch.isEmpty ? [selectionBeforeSearch, selected] : [best]
        _ = state.listChanged(
            itemCount: entries.count,
            preferredIndex: wanted.lazy.compactMap { id in self.entries.firstIndex { $0.id == id } }.first,
            isFiltered: true)
        guard isRevealed else {
            // a person who types is not making a quick switch
            reveal()
            return
        }
        showEntries()
    }

    /// Takes from the session list what the search finds; returns the best match.
    @discardableResult
    private func applySearch() -> AnyHashable? {
        guard !search.isEmpty else {
            entries = listed
            return nil
        }
        let found = search.filter(
            listed.map { WindowSearch.Candidate(id: $0.id, title: $0.displayTitle, appName: $0.appName) })
        let matches = Set(found.matches)
        entries = listed.filter { matches.contains($0.id) }
        return found.best
    }

    private func showEntries() {
        state.updateColumns(host.updatePanels(entries, selectedIndex: state.selectedIndex, search: shownSearch))
        targetExpandedPreview(at: state.selectedIndex)
    }

    /// Gives each shown entry its letter and hands the keys over. The layout is read
    /// once per reveal; the keys of the two recorded shortcuts are left out, because
    /// those chords match first.
    private func assignWindowShortcuts() {
        var session =
            windowShortcuts
            ?? WindowShortcutSession(
                keys: WindowShortcutAllocator.availableKeys(
                    excluding: Set(
                        [preferences.persistentShortcut?.keyCode, preferences.activeAppTabsShortcut?.keyCode]
                            .compactMap { $0 }),
                    modifier: host.keys.windowShortcutModifier))
        let assigned = session.assign(listed.map(\.id))
        windowShortcuts = session
        for index in listed.indices { listed[index].shortcut = assigned[listed[index].id] }
        applySearch()
        host.keys.windowShortcutKeyCodes = Set(assigned.values.map(\.keyCode))
    }

    // MARK: - Closing

    /// Closing always asks first. Meanwhile the keys belong to the question, and the
    /// panels are hidden so that it is on top; they return with the same selection.
    private func askToClose(_ entry: Entry) {
        revealTimer?.invalidate()
        revealTimer = nil
        cancelExpandedPreviewTimer()
        expandedPreview.reset()
        host.hideExpandedPreview()
        host.keys.mode = .passthrough
        host.hidePanels()
        let sessionID = state.sessionID
        host.afterPendingActions { [weak self] in
            // the session can have ended, or a newer one begun, while earlier actions
            // ran; neither is ever revived
            guard let self, state.isConfirming(sessionID: sessionID) else { return }
            host.askToClose(entry)
            // the answer was carried out; the session may have ended while it was open
            guard state.isConfirming(sessionID: sessionID) else { return }
            _ = state.confirmationFinished()
            if isEnabled { host.keys.mode = state.isActive ? tapMode : .watching }
            windowsChanged()
            guard state.isActive else { return }
            // the question can come before the reveal delay has passed
            if isRevealed {
                host.presentPanelsAgain()
            } else {
                reveal()
            }
        }
    }

    // MARK: - Changes while the session is open

    /// The windows or their state changed.
    public func windowsChanged() {
        guard state.isActive else { return }
        let selectedID = entry(at: state.selectedIndex)?.id
        // the tabs were read once, when the list opened: it only loses the tabs of a
        // window that closed
        let fresh =
            state.scope.listsTabs
            ? listed.filter(host.isTracked) : host.entries(in: state.scope, correctsOrder: false)
        let freshByID = Dictionary(fresh.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let currentByID = Dictionary(listed.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let plan = SessionListReconciler.reconcile(
            sessionIds: listed.map(\.id), freshIds: fresh.map(\.id),
            preserving: Set(
                listed.filter { freshByID[$0.id] == nil && host.survivesLocationRefresh($0) }.map(\.id)))
        listed = plan.ids.compactMap { freshByID[$0] ?? currentByID[$0] }
        let best = applySearch()
        if isRevealed {
            assignWindowShortcuts()
            // a window that appeared has no capture yet; before the reveal none has
            if !plan.appeared.isEmpty {
                host.trace("session list grew by \(plan.appeared.count): now \(listed.count) entries")
                host.extendPreviews(to: plan.appeared.compactMap { freshByID[$0] })
            }
        }
        expandedPreview.retainAvailable(Set(entries.map(\.id)))
        let command = state.listChanged(
            itemCount: entries.count,
            preferredIndex: entries.firstIndex { $0.id == selectedID }
                ?? (selectedID == nil ? entries.firstIndex { $0.id == best } : nil) ?? state.selectedIndex,
            isFiltered: !listed.isEmpty)
        if state.isActive, isRevealed { showEntries() }
        if case .cancel = command { perform(command) }
    }

    // MARK: - Enlarged preview

    private func entry(at index: Int) -> Entry? {
        entries.indices.contains(index) ? entries[index] : nil
    }

    private func targetExpandedPreview(at index: Int) {
        let id = entry(at: index)?.id
        // a refresh that keeps the selection neither closes it nor starts its wait again
        guard expandedPreview.targetedWindowID != id else { return }
        cancelExpandedPreviewTimer()
        host.hideExpandedPreview()
        host.cancelExpandedPreview()
        scheduleExpandedPreview(expandedPreview.target(id))
    }

    private func scheduleExpandedPreview(_ request: ExpandedPreviewSession<AnyHashable>.Request?) {
        guard (state.scope.fixedStyle ?? preferences.appearanceMode).supportsExpandedPreview,
            let request, let delay = preferences.expandedPreviewDelay.duration
        else { return }
        expandedPreviewTimer = host.schedule(after: delay, repeats: false) { [weak self] in
            guard let self else { return }
            expandedPreviewTimer = nil
            guard state.isActive,
                let id = expandedPreview.settle(request, availableWindowIDs: Set(entries.map(\.id))),
                let entry = entries.first(where: { $0.id == id }), entry.hasWindow
            else { return }
            host.expandPreview(of: entry)
        }
    }

    private func cancelExpandedPreviewTimer() {
        expandedPreviewTimer?.invalidate()
        expandedPreviewTimer = nil
    }
}
