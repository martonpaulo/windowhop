import AppKit
import WindowHopAccessibility
import WindowHopCapture
import WindowHopKeyboard
import WindowHopKit
import WindowHopSupport
import WindowHopUI

/// Connects the Mac to one `SwitcherSession`, which holds every step and rule of a
/// session (#191): the windows, the panels, the previews, the keys, the timers and
/// the close question. Main thread only.
@MainActor
final class SwitcherController {
    private let preferences: Preferences
    private let store: WindowStore
    private let previews: PreviewProvider
    private let tap: EventTap
    /// Opens the Settings window, which `AppDelegate` owns.
    private let openSettingsWindow: () -> Void
    private let panels: SwitcherPanelGroup
    private lazy var session = SwitcherSession(host: self, preferences: preferences)
    private var mouseMonitor: Any?
    private var configuredEnabled = false

    /// Owned by `AppDelegate`.
    init(
        preferences: Preferences, store: WindowStore, previews: PreviewProvider,
        tap: EventTap, showSettings: @escaping () -> Void
    ) {
        self.preferences = preferences
        self.store = store
        self.previews = previews
        self.tap = tap
        openSettingsWindow = showSettings
        panels = SwitcherPanelGroup(preferences: preferences, previews: previews)
    }

    func wire() {
        tap.onEvent = { [weak self] event in self?.handle(event) }
        store.onChange = { [weak self] in self?.session.windowsChanged() }
        panels.onItemClicked = { [weak self] index in self?.session.entryClicked(index) }
        panels.onItemCloseRequested = { [weak self] index in self?.session.closeRequested(index) }
        panels.onSettingsRequested = { [weak self] in self?.session.openSettings() }
        panels.onPreviewPermissionRequested = { [weak self] in self?.openScreenRecordingSettings() }
        previews.onPreview = { [weak self] id, image in
            self?.panels.updatePreview(id: id, image: image)
        }
        previews.onPreviewUnavailable = { [weak self] id in
            self?.panels.updatePreviewUnavailable(id: id)
        }
        previews.onPermissionRequired = { [weak self] status in
            self?.panels.setPreviewPermissionStatus(status)
        }
        previews.onExpandedPreview = { [weak self] id, image in
            guard let self, session.expandsPreview(of: id) else { return }
            panels.showExpandedPreview(id: id, image: image)
        }
    }

    /// Applies the enabled/permission state: the tap only exists while the switcher
    /// is both enabled and permitted, so a disabled WindowHop adds zero input latency
    /// and native Cmd-Tab behaves exactly as without WindowHop.
    func applyConfiguration(enabled: Bool, granted: Bool) {
        tap.holdModifier = preferences.shortcut.holdModifier
        tap.persistentShortcut = preferences.persistentShortcut
        tap.currentAppShortcut = preferences.currentAppShortcut
        tap.appTabsShortcut = preferences.activeAppTabsShortcut
        configuredEnabled = enabled && granted
        if configuredEnabled {
            session.setEnabled(true)
            if tap.start(), !session.isActive {
                tap.mode = .watching
            }
        } else {
            session.setEnabled(false)
            tap.stop()
        }
    }

    /// After a wake, an unlock or a change of app: without this, a tap that macOS
    /// refused or turned off left WindowHop looking active while ⌘Tab stayed native.
    func restoreTap() {
        guard configuredEnabled else { return }
        tap.restore()
    }

    /// Driven by the Settings shortcut recorder: while it records, the tap passes
    /// every key in `watching`, so pressing an already-active chord reaches the
    /// recorder instead of opening a session.
    func setShortcutRecordingActive(_ active: Bool) {
        tap.isRecordingShortcut = active
    }

    private func handle(_ event: SwitcherInputEvent) {
        let start = CFAbsoluteTimeGetCurrent()
        session.handle(event)
        let handledMs = (CFAbsoluteTimeGetCurrent() - start) * 1000
        Log.session.debug("event handled in \(handledMs, format: .fixed(precision: 2), privacy: .public)ms")
    }

    private func openScreenRecordingSettings() {
        session.end()
        if ScreenRecordingPermission.status == .notDetermined {
            _ = ScreenRecordingPermission.request()
        } else {
            ScreenRecordingPermission.openSystemSettings()
        }
    }

    /// Resolves this session's target displays and rebuilds the panel set.
    ///
    /// Displays are read live at session start: nothing is cached, and nothing
    /// observes them while WindowHop is idle. A display unplugged between two
    /// sessions is therefore accounted for by the next open, with no invalidation
    /// path to get wrong.
    private func preparePanels(tileCount: Int, fixedStyle: AppearanceMode?) {
        let connected = DisplayRegistry.connectedDisplays()
        let targetIDs = Set(
            PanelDisplayResolver.targets(
                placement: preferences.switcherDisplayPlacement,
                chosenDisplayID: preferences.switcherDisplayID,
                available: connected.map(\.descriptor),
                pointerDisplayID: DisplayRegistry.pointerDisplayID()
            ).map(\.id))
        let targets = connected.filter { targetIDs.contains($0.descriptor.id) }
        let metrics = SwitcherTileView.Metrics.current(preferences, mode: fixedStyle)
        panels.prepare(for: targets, tileCount: tileCount, metrics: metrics, fixedStyle: fixedStyle)
        Log.panel.debug(
            """
            panels prepared: \(targets.count, privacy: .public) display(s), \
            placement \(self.preferences.switcherDisplayPlacement.rawValue, privacy: .public), \
            tile \(Int(metrics.tileSize.width), privacy: .public)x\(Int(metrics.tileSize.height), privacy: .public) pt, \
            icon \(Int(self.preferences.iconSize), privacy: .public) pt
            """)
    }

    /// Force Quit is never the default, never silent, and always a second,
    /// explicitly destructive confirmation after a failed graceful Quit.
    private func runForceQuitConfirmation(_ app: TrackedApp) {
        let name =
            app.name
            ?? String(
                localized: "the application",
                comment: "Stands in for an application name in the Force Quit alert.")
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = String(localized: "Force Quit \(name)?")
        alert.informativeText = String(
            localized:
                "\(name) didn't quit when asked. Force quitting ends it immediately and any unsaved changes will be lost."
        )
        alert.addButton(withTitle: String(localized: "Cancel"))
        let forceButton = alert.addButton(withTitle: String(localized: "Force Quit"))
        forceButton.hasDestructiveAction = true
        if alert.runModal() == .alertSecondButtonReturn {
            WindowActions.forceQuit(app)
        }
    }
}

// MARK: - The session's view of the Mac

extension SwitcherController: SwitcherSessionHost {
    var keys: EventTap { tap }

    // MARK: Windows

    func entries(in scope: SwitcherScope, correctsOrder: Bool) -> [SwitcherItem] {
        if correctsOrder { store.reconcileOrder() }
        return store.snapshot(scope: scope)
    }

    func isTracked(_ entry: SwitcherItem) -> Bool { store.tracks(entry) }

    func survivesLocationRefresh(_ entry: SwitcherItem) -> Bool { store.survivesLocationRefresh(entry) }

    func checkWindows(of entries: [SwitcherItem], readsTabGroups: Bool) {
        // a missed destroy notification once produced a duplicate entry; validate the
        // windows, once each: the tabs list has several entries for one
        store.pruneIfDead(Array(Set(entries.compactMap { $0.trackedWindow?.ax })))
        // a live window merge sends no notification; see the tab bars now
        if readsTabGroups { store.rereadTabGroups(of: entries) }
        // an app that ignored AX while it launched is otherwise never seen (#156)
        store.reviveObservers()
    }

    var frontmostProcessID: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }

    func processID(of entry: SwitcherItem) -> pid_t? { entry.window?.appProcessID }

    func readTabs(
        of entries: [SwitcherItem], completion: @escaping @MainActor ([SwitcherItem], Int) -> Void
    ) {
        let app = entries.first?.trackedWindow?.app
        store.readTabs(
            of: entries, source: TabSource(bundleIdentifier: app?.bundleIdentifier), completion: completion)
    }

    // MARK: Panels

    func showPanels(
        _ entries: [SwitcherItem], selectedIndex: Int, search: ShownSearch?, isPersistent: Bool,
        scope: SwitcherScope
    ) -> Int {
        preparePanels(tileCount: search?.listedCount ?? entries.count, fixedStyle: scope.fixedStyle)
        panels.show(
            items: entries, selectedIndex: selectedIndex, search: search,
            presentationMode: isPersistent ? .persistent : .cycling)
        return panels.columnsPerRow
    }

    func updatePanels(_ entries: [SwitcherItem], selectedIndex: Int, search: ShownSearch?) -> Int {
        panels.update(items: entries, selectedIndex: selectedIndex, search: search)
        return panels.columnsPerRow
    }

    func selectInPanels(_ index: Int) { panels.select(index) }
    func hidePanels() { panels.hide() }
    func presentPanelsAgain() { panels.presentAgain(presentationMode: .persistent) }
    // the provider's cache is the only owner of images between sessions, so a closed
    // window or a switch to App Icons, which empties it, leaves none alive
    func releasePanels() { panels.releasePreviewContent() }

    // MARK: Previews

    func beginPreviews(of entries: [SwitcherItem]) {
        // one preflight per session: it costs 14-18 ms on main (#120), and the
        // provider reuses this read for every window that joins the session
        let permissionStatus = ScreenRecordingPermission.status
        panels.setPreviewPermissionStatus(permissionStatus)
        previews.beginSession(
            items: entries, spec: SwitcherPanel.tileCaptureSpec(preferences), scale: panels.captureScale,
            permissionStatus: permissionStatus)
    }

    func extendPreviews(to entries: [SwitcherItem]) {
        previews.extendSession(
            items: entries, spec: SwitcherPanel.tileCaptureSpec(preferences), scale: panels.captureScale)
    }

    func endPreviews() { previews.endSession() }

    func expandPreview(of entry: SwitcherItem) {
        if let image = previews.expandedPreview(for: entry.id) {
            panels.showExpandedPreview(id: entry.id, image: image)
        }
        previews.requestExpandedPreview(
            item: entry, targetSize: SwitcherPanel.expandedPreviewContentSize, scale: panels.captureScale)
    }

    func cancelExpandedPreview() { previews.cancelExpandedPreview() }
    func hideExpandedPreview() { panels.hideExpandedPreview() }

    // MARK: Actions

    func activate(_ entry: SwitcherItem) {
        if let window = entry.trackedWindow { WindowActions.activate(window, tab: entry.tab) }
    }

    func afterPendingActions(_ action: @escaping @MainActor @Sendable () -> Void) {
        WindowActions.afterPendingActions(action)
    }

    /// Cancel is the default of the native question.
    func askToClose(_ item: SwitcherItem) {
        let app = item.trackedWindow?.app
        let isOwnEntry = item.trackedWindow?.isOwnSettingsEntry ?? false
        let offersQuit = !isOwnEntry && app != nil
        let quitEscalatesToForce = app?.quitRequested ?? false

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = SwitcherTileView.closeConfirmationMessage(for: item)
        alert.informativeText =
            quitEscalatesToForce
            ? String(
                localized:
                    "\(item.appName) was already asked to quit and is still running. Closing the window still uses the normal, safe path."
            )
            : String(localized: "If the window has unsaved changes, \(item.appName) will ask about them.")
        alert.addButton(withTitle: String(localized: "Cancel"))
        let closeButton = alert.addButton(withTitle: String(localized: "Close Window"))
        closeButton.hasDestructiveAction = true
        if offersQuit {
            let quitTitle =
                quitEscalatesToForce
                ? String(localized: "Force Quit \(item.appName)…")
                : String(localized: "Quit \(item.appName)")
            let quitButton = alert.addButton(withTitle: quitTitle)
            quitButton.hasDestructiveAction = true
        }
        NSApp.activate()
        let response = alert.runModal()

        switch response {
        case .alertSecondButtonReturn:
            if let window = item.trackedWindow, store.tracks(item) { WindowActions.close(window) }
        case .alertThirdButtonReturn:
            // the target may have vanished while the dialog was up; then do nothing
            if let app, !app.runningApplication.isTerminated {
                if quitEscalatesToForce {
                    runForceQuitConfirmation(app)
                } else {
                    WindowActions.quit(app)
                }
            }
        default:
            break
        }
    }

    func showSettings() { openSettingsWindow() }

    func watchOutsideClicks(_ isOn: Bool) {
        if let mouseMonitor, !isOn {
            NSEvent.removeMonitor(mouseMonitor)
            self.mouseMonitor = nil
        } else if isOn, mouseMonitor == nil {
            mouseMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
                    // global monitors deliver on the main thread
                    MainActor.assumeIsolated { self?.session.clickedOutside() }
                }
        }
    }

    func isPressed(_ modifier: CGEventFlags) -> Bool {
        NSEvent.modifierFlags.contains(nsModifier(of: modifier))
    }

    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func schedule(
        after delay: TimeInterval, repeats: Bool, _ action: @escaping @MainActor () -> Void
    ) -> any SwitcherTimer {
        let timer = Timer(timeInterval: delay, repeats: repeats) { _ in
            MainActor.assumeIsolated { action() }
        }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    func trace(_ message: @autoclosure () -> String) {
        let text = message()
        Log.session.debug("\(text, privacy: .public)")
    }

    private func nsModifier(of flags: CGEventFlags) -> NSEvent.ModifierFlags {
        if flags.contains(.maskAlternate) { return .option }
        if flags.contains(.maskControl) { return .control }
        return .command
    }
}
