import Foundation

/// Which windows a switcher session lists: every eligible window, or only the
/// windows of one application's process (#138). `SwitcherState` owns it for
/// the length of a session, and every snapshot of that session respects it.
public enum SwitcherScope: Equatable, Sendable {
    case allWindows
    case application(pid: pid_t)

    /// Whether a window owned by `processID` belongs to this scope. A window
    /// whose process is unknown belongs only to the all-windows scope.
    public func includes(processID: pid_t?) -> Bool {
        switch self {
        case .allWindows: return true
        case .application(let pid): return processID == pid
        }
    }
}
