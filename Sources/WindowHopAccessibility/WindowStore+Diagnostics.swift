import AppKit
import WindowHopKit

/// Settings › Diagnostics' view of the store (#157).
extension WindowStore {
    /// What the switcher does with `window` under `policy`: the one classification
    /// the snapshot and Settings › Diagnostics share (#157).
    static func outcome(
        of window: TrackedWindow, policy: WindowInclusionPolicy, activeScreen: NSScreen?
    ) -> WindowEligibility.Outcome {
        WindowEligibility.outcome(
            isActual: window.isActual, displayState(of: window, activeScreen: activeScreen), policy: policy)
    }

    /// What the display rules need to know about `window` right now.
    static func displayState(of window: TrackedWindow, activeScreen: NSScreen?) -> WindowDisplayState {
        WindowDisplayState(
            isMinimized: window.isMinimized,
            isAppHidden: window.app?.isHidden ?? false,
            // own AX windows are never tracked (own pid is excluded); the only
            // own entry that exists is the registered Settings window
            isOwnWindow: window.isOwnSettingsEntry,
            isOwnSettingsWindow: window.isOwnSettingsEntry,
            isTabbed: window.isTabbed,
            isPictureInPicture: window.isPictureInPicture ?? false,
            isOnCurrentSpace: window.isOnCurrentSpace,
            isOnActiveDisplay: activeScreen.map { window.isOn(screen: $0) } ?? true)
    }

    /// Every tracked app with its observer's state and its windows' outcomes under
    /// the current settings, counted like `snapshot()`. WindowHop's own Settings
    /// entry belongs to no tracked app, so it is the one window the trace counts
    /// and the pane does not.
    public func diagnostics() async -> [AppDiagnostics] {
        var statuses: [pid_t: ObserverStatus] = [:]
        for app in apps.values {
            let isProhibited = app.runningApplication.activationPolicy == .prohibited
            statuses[app.pid] = await app.observer.status(isProhibited: isProhibited)
        }
        // the windows are read after the awaits, so the counts are of one moment
        resolveFloatingWindows()
        let policy = preferences.windowInclusionPolicy
        let activeScreen = NSScreen.main
        // an app that quit during the awaits is gone from `apps` and from the list
        return Self.diagnostics(
            apps: Array(apps.values), windows: windows, statuses: statuses
        ) { Self.outcome(of: $0, policy: policy, activeScreen: activeScreen) }
    }

    /// One row per app with a status, counting each of its windows by `classify`.
    /// A row carries the app's name and bundle identifier and the counts only,
    /// never a window's title or document.
    static func diagnostics(
        apps: [TrackedApp], windows: [TrackedWindow], statuses: [pid_t: ObserverStatus],
        classify: (TrackedWindow) -> WindowEligibility.Outcome
    ) -> [AppDiagnostics] {
        var counts: [pid_t: WindowCounts] = [:]
        for window in windows {
            guard let pid = window.app?.pid else { continue }
            counts[pid, default: WindowCounts()].add(classify(window))
        }
        return apps.compactMap { app in
            guard let status = statuses[app.pid] else { return nil }
            return AppDiagnostics(
                pid: app.pid, name: app.name, bundleIdentifier: app.bundleIdentifier,
                status: status, windows: counts[app.pid] ?? WindowCounts())
        }
    }

    /// Settings › Diagnostics › Rescan: one more attempt for every observer that
    /// gave up or was refused, then the inventory pass a Space change runs.
    public func rescan() {
        reviveObservers()
        refreshInventory(reason: "diagnostics")
    }

    /// An app's observer changed phase; only an open Diagnostics pane listens.
    func observerStatusChanged() {
        onDiagnosticsChange?()
    }
}
