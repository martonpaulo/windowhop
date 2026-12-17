import Foundation

/// What a window switch asks of the chosen window, in order, before its app is
/// asked to activate.
public enum ActivationStep: Equatable, Sendable {
    /// Takes the window out of the Dock first: raising a minimized window alone
    /// can bring the app's other windows forward instead.
    case restore
    case makeMain
    case raise
    /// Last, because each native tab is a window of its own and raising the
    /// group's earlier window would select its tab again.
    case selectTab

    public static func steps(isMinimized: Bool, selectsTab: Bool) -> [ActivationStep] {
        (isMinimized ? [.restore] : []) + [.makeMain, .raise] + (selectsTab ? [.selectTab] : [])
    }
}

/// When a window switch asks the app to activate (#196).
///
/// The steps above are answered by the target app, and each can wait for the
/// Accessibility timeout, so a busy app held the switch back for up to about 2 s.
/// The app is therefore asked once, at the first of two moments: when the steps
/// are done, or at `limit`. The steps go first whenever the app answers in time,
/// because activation brings the app's main window forward: asking before the
/// chosen window is the main one would raise another window, also on another
/// display (#41).
///
/// A switch that is no longer the newest does nothing: otherwise a slow earlier
/// one would take the front from the one chosen after it.
@MainActor
public final class ActivationSequence {
    /// Long enough for an app that answers, short enough to feel immediate.
    public static let limit: DispatchTimeInterval = .milliseconds(250)

    private let isNewest: () -> Bool
    private let activate: () -> Void
    private let superseded: () -> Void
    private var isSettled = false

    public init(
        isNewest: @escaping () -> Bool, activate: @escaping () -> Void, superseded: @escaping () -> Void
    ) {
        self.isNewest = isNewest
        self.activate = activate
        self.superseded = superseded
    }

    /// Call when the steps are done and again when `limit` has passed; the first
    /// call decides and the second does nothing.
    public func settle() {
        guard !isSettled else { return }
        isSettled = true
        if isNewest() {
            activate()
        } else {
            superseded()
        }
    }
}
