import AppKit
import ApplicationServices
import WindowHopKit
import WindowHopSupport

/// Reads the tabs of given windows for the tabs list (#192). Only the list's
/// shortcut asks for it, so a switched-off list costs nothing.
extension WindowStore {
    /// One tab button's values, read on the AX reads queue.
    struct TabRead: Sendable {
        let element: AXUIElement
        let title: String?
        let isSelected: Bool
    }

    /// Replaces each window with its tabs, or keeps it when it has no readable
    /// tab, and says which entry is the current one. `completion` runs on main.
    package func readTabs(
        of windows: [SwitcherItem], source: TabSource,
        completion: @escaping @MainActor ([SwitcherItem], Int) -> Void
    ) {
        let elements = windows.map { $0.trackedWindow?.ax }
        // a main-actor closure, so the entries never leave main
        let deliver: @MainActor @Sendable ([[TabRead]]) -> Void = { tabs in
            let list = AppTabList.make(selectedTabs: tabs.map { $0.map(\.isSelected) })
            completion(
                list.entries.map { entry in
                    Self.item(for: windows[entry.window], tab: entry.tab.map { tabs[entry.window][$0] })
                }, list.initialIndex)
        }
        BackgroundWork.axReadsQueue.async {
            let start = CFAbsoluteTimeGetCurrent()
            let tabs = Self.tabReads(of: elements, source: source)
            let readMs = (CFAbsoluteTimeGetCurrent() - start) * 1000
            Log.windows.debug(
                """
                tabs list: \(tabs.reduce(0) { $0 + $1.count }, privacy: .public) tab(s) in \
                \(elements.count, privacy: .public) window(s), \
                \(readMs, format: .fixed(precision: 2), privacy: .public)ms
                """)
            DispatchQueue.main.async { deliver(tabs) }
        }
    }

    /// The tabs of each window, empty where none is readable. The first app that
    /// does not answer within the AX timeout ends the pass: the windows all
    /// belong to one app, and asking again would only wait again.
    nonisolated static func tabReads(of windows: [AXUIElement?], source: TabSource) -> [[TabRead]] {
        var result: [[TabRead]] = []
        for window in windows {
            guard let window else {
                result.append([])
                continue
            }
            do {
                let buttons = try TabStripSearch.tabButtons(in: window, source: source) { element in
                    let read = try element.attributes([kAXRoleAttribute, kAXSubroleAttribute, kAXChildrenAttribute])
                    return TabStripSearch.Node(
                        role: read.role, subrole: read.subrole, children: read.children ?? [])
                }
                result.append(
                    try buttons.map { button in
                        let read = try button.attributes([kAXTitleAttribute, kAXValueAttribute])
                        return TabRead(element: button, title: read.title, isSelected: read.number == 1)
                    })
            } catch {
                break
            }
        }
        return result + Array(repeating: [], count: windows.count - result.count)
    }

    /// The list's entry for `tab` of `window`, or for the window itself.
    static func item(for window: SwitcherItem, tab: TabRead?) -> SwitcherItem {
        guard let tab else {
            var item = window
            item.isClosable = false
            return item
        }
        var item = SwitcherItem(
            id: tab.element, window: window.window,
            title: TitleResolver.resolve(
                axTitle: tab.title.map(AppTabList.title(fromAccessibilityTitle:)),
                documentPath: nil, appName: window.appName),
            appName: window.appName, icon: window.icon, tabCount: nil)
        item.tab = tab.element
        item.isClosable = false
        return item
    }
}
