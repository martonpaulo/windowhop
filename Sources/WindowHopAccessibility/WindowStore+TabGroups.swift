import AppKit
import ApplicationServices
import WindowHopKit
import WindowHopSupport

/// Tab groups: tabs are never independent entries (`TabGroupResolver`).
extension WindowStore {
    func tabDescriptor(_ window: TrackedWindow, listed: Set<AXUIElement>? = nil)
        -> TabGroupResolver.WindowDescriptor<UUID>
    {
        TabGroupResolver.WindowDescriptor(
            id: window.stableId,
            title: window.title,
            isTabbed: window.isTabbed,
            groupIds: window.tabGroupIds,
            frame: window.frame,
            reportedTabTitles: window.reportedTabTitles,
            isListed: window.ax.map { listed?.contains($0) ?? false } ?? false)
    }

    func updateTabGroup(
        for window: TrackedWindow, tabs: TabObservation, isFocusEvent: Bool, listed: Set<AXUIElement>?
    ) {
        // cheap fast path: an incomplete read changes nothing, and a window with no
        // tab bar and no group membership has nothing to maintain
        switch tabs {
        case .unknown: return
        case .standalone: guard window.tabGroupIds != nil else { return }
        case .group: break
        }
        let sameApp = windows.filter { $0.app === window.app && $0 !== window }
        applyTabStates(
            TabGroupResolver.resolve(
                active: tabDescriptor(window),
                observation: tabs,
                sameAppWindows: sameApp.map { tabDescriptor($0, listed: listed) },
                isFocusEvent: isFocusEvent))
    }

    func applyTabStates(_ changes: [UUID: TabGroupResolver.WindowTabState<UUID>]) {
        guard !changes.isEmpty else { return }
        for window in windows {
            if let change = changes[window.stableId] {
                Log.windows.debug(
                    """
                    tabs: change \(Self.traceId(window), privacy: .public) \
                    tabbed \(window.isTabbed, privacy: .public)->\(change.isTabbed, privacy: .public) \
                    group \(window.tabGroupIds?.count ?? 0, privacy: .public)->\
                    \(change.groupIds?.count ?? 0, privacy: .public)
                    """)
                window.isTabbed = change.isTabbed
                window.tabGroupIds = change.groupIds
            }
        }
    }

    /// Title-free debug tab trace (#82): only windows with a tab bar or
    /// a recorded group are logged. `frameEqualsGroup` compares the window's frame with
    /// its group's active member, rounded like TabGroupResolver does.
    func traceTabEvent(
        _ notification: String, window: TrackedWindow, tabs: TabObservation,
        before: (isTabbed: Bool, groupCount: Int?)
    ) {
        guard Log.isWindowsDebugEnabled else { return }
        let observation: String
        switch tabs {
        case .unknown: observation = "unknown"
        case .standalone: observation = "standalone"
        case .group(let titles): observation = "group(\(titles.count))"
        }
        guard before.groupCount != nil || window.tabGroupIds != nil || observation.hasPrefix("group")
        else { return }
        let activeMember = windows.first {
            window.tabGroupIds?.contains($0.stableId) == true && !$0.isTabbed && $0 !== window
        }
        let frameEqualsGroup =
            activeMember.map { member -> String in
                guard let a = member.frame?.integral, let b = window.frame?.integral else { return "?" }
                return a == b ? "yes" : "no"
            } ?? "-"
        let hiddenTabs = windows.filter { $0.app === window.app && $0.isTabbed }.count
        Log.windows.debug(
            """
            tabs: \(notification, privacy: .public) \(Self.traceId(window), privacy: .public) \
            \(observation, privacy: .public) \
            tabbed \(before.isTabbed, privacy: .public)->\(window.isTabbed, privacy: .public) \
            group \(before.groupCount ?? 0, privacy: .public)->\
            \(window.tabGroupIds?.count ?? 0, privacy: .public) \
            frameEqualsGroup \(frameEqualsGroup, privacy: .public) appHiddenTabs \(hiddenTabs, privacy: .public)
            """)
    }
}
