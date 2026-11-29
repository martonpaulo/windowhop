import Foundation

/// What Settings › Diagnostics says about one app's AX observer (#157): the
/// facts that tell an app WindowHop cannot hear apart from one it hears.
public enum ObserverStatus: String, CaseIterable, Sendable {
    /// The app accepted the subscription; its windows are reported.
    case observing
    /// An attempt is running, or the app was not started yet.
    case starting
    /// The app stayed unresponsive through every launch attempt.
    case gaveUp
    /// The app answered that it does not support the notification.
    case refused
    /// The app's activation policy keeps it out of observation.
    case notObserved

    /// The status of an app with `phase` and `lastFailure`; nil for a stopped
    /// observer, whose app is no longer listed. A prohibited activation
    /// policy wins, since such an app is never started.
    public static func classify(
        phase: ObserverLifecycle.Phase, lastFailure: ObserverLifecycle.Failure?,
        isProhibited: Bool
    ) -> ObserverStatus? {
        if isProhibited { return .notObserved }
        switch phase {
        case .ready: return .observing
        case .subscribing: return .starting
        case .stopped: return nil
        case .idle:
            switch lastFailure {
            case .exhausted: return .gaveUp
            case .refused: return .refused
            case nil: return .starting
            }
        }
    }

    public var displayName: String {
        switch self {
        case .observing: String(localized: "Observing")
        case .starting: String(localized: "Starting")
        case .gaveUp: String(localized: "Gave up")
        case .refused: String(localized: "Refused")
        case .notObserved: String(localized: "Not observed")
        }
    }

    /// Whether the status explains a window missing from the switcher.
    public var isProblem: Bool {
        self == .gaveUp || self == .refused
    }
}
