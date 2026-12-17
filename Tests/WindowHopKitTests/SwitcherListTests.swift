import Foundation
import Testing

@testable import WindowHopKit

/// The list of a session, from the windows as values (#191).
struct SwitcherListTests {
    private func window(
        _ id: String, app: String = "Editor", pid: pid_t = 1, title: String = "Notes", document: String? = nil,
        isActual: Bool = true, isMinimized: Bool = false, isTabbed: Bool = false, isHere: Bool = true
    ) -> ListedWindow<String, String> {
        ListedWindow(
            id: id, appID: app, processID: pid, title: title, documentPath: document, isActual: isActual,
            state: WindowDisplayState(
                isMinimized: isMinimized, isAppHidden: false, isOwnWindow: false, isTabbed: isTabbed,
                isOnCurrentSpace: isHere, isOnActiveDisplay: true))
    }

    @Test func theListKeepsTheOrderAndCountsWhatItLeavesOut() {
        let list = SwitcherList.build(
            [window("b"), window("panel", isActual: false), window("tab", isTabbed: true), window("a")],
            scope: .allWindows, policy: WindowInclusionPolicy())
        #expect(list.entries.map(\.id) == ["b", "a"])
        #expect(list.counts.tracked == 4)
        #expect(list.counts.notActual == 1)
        #expect(list.counts.excluded == [.tabbed: 1])
    }

    @Test func onlyWindowsInScopeAreCountedOrNamed() {
        let windows = [
            window("a", document: "/work/Notes.txt"),
            window("b", pid: 2, document: "/archive/Notes.txt"),
        ]
        let all = SwitcherList.build(windows, scope: .allWindows, policy: WindowInclusionPolicy())
        #expect(all.entries.map(\.displayTitle) == ["Notes — work", "Notes — archive"])
        let one = SwitcherList.build(windows, scope: .application(pid: 1), policy: WindowInclusionPolicy())
        #expect(one.entries == [.init(id: "a", displayTitle: "Notes")])
        #expect(one.counts.tracked == 1)
    }

    @Test func aHiddenWindowDoesNotChangeTheNameOfAShownOne() {
        let list = SwitcherList.build(
            [window("a", document: "/work/Notes.txt"), window("b", document: "/archive/Notes.txt", isMinimized: true)],
            scope: .allWindows, policy: WindowInclusionPolicy())
        #expect(list.entries.map(\.displayTitle) == ["Notes"])
    }

    @Test func onlyAStaleSpaceKeepsAWindowInAnOpenSession() {
        let policy = WindowInclusionPolicy(includeOtherSpaces: false)
        let away = window("a", isHere: false)
        #expect(SwitcherList.build([away], scope: .allWindows, policy: policy).entries.isEmpty)
        #expect(SwitcherList.survivesLocationRefresh(isActual: true, away.state, policy: policy))
        #expect(!SwitcherList.survivesLocationRefresh(isActual: false, away.state, policy: policy))
        let minimized = window("b", isMinimized: true, isHere: false).state
        #expect(!SwitcherList.survivesLocationRefresh(isActual: true, minimized, policy: policy))
    }
}
