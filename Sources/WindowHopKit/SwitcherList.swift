import Foundation

/// One tracked window as the list rules see it: values only, read at one moment.
public struct ListedWindow<ID: Hashable, AppID: Hashable> {
    public let id: ID
    public let appID: AppID
    /// The owning process; nil when unknown.
    public let processID: pid_t?
    public let title: String
    /// The raw `AXDocument` value, for `CollisionLabel`.
    public let documentPath: String?
    /// `WindowEligibility.isActualWindow` at the latest read.
    public let isActual: Bool
    public let state: WindowDisplayState

    public init(
        id: ID, appID: AppID, processID: pid_t?, title: String, documentPath: String?,
        isActual: Bool, state: WindowDisplayState
    ) {
        self.id = id
        self.appID = appID
        self.processID = processID
        self.title = title
        self.documentPath = documentPath
        self.isActual = isActual
        self.state = state
    }
}

/// Which tracked windows a session lists, and under which name (#191).
public enum SwitcherList {
    public struct Entry<ID: Hashable>: Equatable {
        public let id: ID
        /// The title, qualified when another shown window of the app has it too.
        public let displayTitle: String
    }

    public struct Result<ID: Hashable> {
        /// The shown windows, in the order given.
        public let entries: [Entry<ID>]
        /// What happened to every window in scope.
        public let counts: WindowCounts
    }

    /// `windows` in the order to show them. The scope comes before every other
    /// rule, so the counts and the names see only the windows in it.
    public static func build<ID, AppID>(
        _ windows: [ListedWindow<ID, AppID>], scope: SwitcherScope, policy: WindowInclusionPolicy
    ) -> Result<ID> {
        var counts = WindowCounts()
        let shown = windows.filter { window in
            guard scope.includes(processID: window.processID) else { return false }
            let outcome = WindowEligibility.outcome(isActual: window.isActual, window.state, policy: policy)
            counts.add(outcome)
            return outcome == .shown
        }
        // windows of one name are told apart among the ones really shown
        let labels = CollisionLabel.labels(
            for: shown.map { CollisionLabel.Entry(appId: $0.appID, title: $0.title, documentPath: $0.documentPath) })
        return Result(
            entries: zip(shown, labels).map { Entry(id: $0.id, displayTitle: $1) }, counts: counts)
    }

    /// Whether an open session keeps a window that the fresh list lacks. Its Space
    /// and display go stale for a moment while macOS updates them, and dropping the
    /// entry for that would make the list flicker; every other rule still counts.
    public static func survivesLocationRefresh(
        isActual: Bool, _ state: WindowDisplayState, policy: WindowInclusionPolicy
    ) -> Bool {
        var settled = state
        settled.isOnCurrentSpace = true
        settled.isOnActiveDisplay = true
        return isActual && WindowEligibility.shouldDisplay(settled, policy: policy)
    }
}
