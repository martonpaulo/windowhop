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

    /// What the switch asks again once the app was asked to activate (#199). With
    /// "When switching to an application, switch to a Space with open windows for
    /// the application" off, a raise before the activation alone landed on the
    /// chosen window on another Space 1 time of 2; raise, activate, raise landed
    /// 2 of 2, as did activate, raise, which #41 rules out.
    public static func stepsAfterActivation(selectsTab: Bool) -> [ActivationStep] {
        [.raise] + (selectsTab ? [.selectTab] : [])
    }
}

/// Asks the app to activate once the steps above are done (#196), then has the
/// window raised again (#199). They go first, because activation brings the
/// app's main window forward: asking before the chosen window is the main one
/// would raise another window, also on another display (#41).
///
/// A switch that is no longer the newest does nothing: otherwise a slow earlier
/// one would take the front from the one chosen after it.
@MainActor
public final class ActivationSequence {
    private let isNewest: () -> Bool
    private let activate: () -> Void
    private let afterActivation: () -> Void
    private let superseded: () -> Void

    public init(
        isNewest: @escaping () -> Bool, activate: @escaping () -> Void,
        afterActivation: @escaping () -> Void, superseded: @escaping () -> Void
    ) {
        self.isNewest = isNewest
        self.activate = activate
        self.afterActivation = afterActivation
        self.superseded = superseded
    }

    /// Call when the steps are done.
    public func stepsFinished() {
        if isNewest() {
            activate()
            afterActivation()
        } else {
            superseded()
        }
    }
}
