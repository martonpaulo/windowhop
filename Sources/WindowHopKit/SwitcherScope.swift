import Foundation

/// What a switcher session lists: every eligible window, only the windows of
/// one application's process (#138), or the tabs of that application's windows
/// (#192). `SwitcherState` owns it for the length of a session, and every
/// snapshot of that session respects it.
public enum SwitcherScope: Equatable, Sendable {
    case allWindows
    case application(pid: pid_t)
    /// The opt-in tabs list, the one session whose entries are tabs.
    case applicationTabs(pid: pid_t)

    /// Whether a window owned by `processID` belongs to this scope. A window
    /// whose process is unknown belongs only to the all-windows scope.
    public func includes(processID: pid_t?) -> Bool {
        switch self {
        case .allWindows: return true
        case .application(let pid), .applicationTabs(let pid): return processID == pid
        }
    }

    public var listsTabs: Bool {
        if case .applicationTabs = self { return true }
        return false
    }

    /// The style this session is drawn in, or nil for the chosen one. Tabs of
    /// one app share its icon, so only List's titles tell them apart, and a
    /// background tab has no picture to capture.
    public var fixedStyle: AppearanceMode? { listsTabs ? .list : nil }

    /// Whether Delete and the Close control work. A tabs list has none: closing
    /// acts on windows, and would close every tab of the window.
    public var allowsClosing: Bool { !listsTabs }
}
