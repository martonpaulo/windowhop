import Foundation
import Testing
import WindowHopTestSupport

@testable import WindowHopKit

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// The tabs list's rules (#192): where tabs are, which entries the list has,
/// and how it starts and ends.
@MainActor
struct AppTabsTests {
    // MARK: - Finding tabs

    /// A fake accessibility element.
    private final class Element {
        let role: String
        let subrole: String?
        let children: [Element]

        init(_ role: String, _ subrole: String? = nil, _ children: [Element] = []) {
            self.role = role
            self.subrole = subrole
            self.children = children
        }
    }

    private struct NoAnswer: Error {}

    private static func tab() -> Element { Element("AXRadioButton", "AXTabButton") }

    private func buttons(_ window: Element, _ source: TabSource) -> [Element] {
        TabStripSearch.tabButtons(in: window, source: source) {
            TabStripSearch.Node(role: $0.role, subrole: $0.subrole, children: $0.children)
        }
    }

    private func isSame(_ found: [Element], _ expected: [Element]) -> Bool {
        found.elementsEqual(expected, by: ===)
    }

    /// The shape measured in Brave on macOS 27: the strip is seven groups deep,
    /// beside the page.
    @Test func browserTabStripIsFoundDeepInTheWindow() {
        let tabs = [Self.tab(), Self.tab(), Self.tab()]
        let strip = Element("AXTabGroup", nil, tabs + [Element("AXButton")])
        let nested = (0..<6).reduce(strip) { child, _ in Element("AXGroup", nil, [child]) }
        let window = Element("AXWindow", "AXStandardWindow", [nested])

        #expect(isSame(buttons(window, .browserTabStrip), tabs))
        #expect(buttons(window, .nativeTabBar).isEmpty, "only a browser is searched below the window")
    }

    /// The shape measured in Finder on macOS 27.
    @Test func nativeTabBarIsAChildOfTheWindow() {
        let tabs = [Self.tab(), Self.tab()]
        let window = Element(
            "AXWindow", nil, [Element("AXSplitGroup"), Element("AXTabGroup", nil, tabs + [Element("AXButton")])])

        #expect(isSame(buttons(window, .nativeTabBar), tabs))
    }

    /// A tab view in an app's content is not the window's tabs.
    @Test func aTabViewInsideTheContentIsNotTabs() {
        let content = Element("AXGroup", nil, [Element("AXTabGroup", nil, [Self.tab(), Self.tab()])])
        #expect(buttons(Element("AXWindow", nil, [content]), .nativeTabBar).isEmpty)
    }

    /// A page's own tab controls are never listed, and the page is never read.
    @Test func aWebPageIsNeverSearched() {
        let page = Element("AXWebArea", nil, [Element("AXTabGroup", nil, [Self.tab()])])
        let tabs = [Self.tab()]
        let window = Element("AXWindow", nil, [page, Element("AXTabGroup", nil, tabs)])
        var readPageContent = false

        let found = TabStripSearch.tabButtons(in: window, source: .browserTabStrip) { element in
            if element === page.children[0] { readPageContent = true }
            return TabStripSearch.Node(role: element.role, subrole: element.subrole, children: element.children)
        }

        #expect(isSame(found, tabs))
        #expect(!readPageContent)
    }

    /// A strip that wraps its tabs, or gives them no subrole, still counts in a browser.
    @Test func wrappedTabsAreFoundInABrowser() {
        let tabs = [Element("AXRadioButton"), Self.tab()]
        let strip = Element("AXTabGroup", nil, [Element("AXGroup", nil, tabs)])
        #expect(isSame(buttons(Element("AXWindow", nil, [strip]), .browserTabStrip), tabs))
    }

    @Test func aWindowThatDoesNotAnswerEndsTheSearch() {
        #expect(throws: NoAnswer.self) {
            _ = try TabStripSearch.tabButtons(in: Self.tab(), source: .browserTabStrip) {
                (_: Element) throws -> TabStripSearch.Node<Element> in throw NoAnswer()
            }
        }
    }

    /// An endless tree stops at the bounds instead of hanging the read.
    @Test func theSearchIsBounded() {
        var reads = 0
        let found = TabStripSearch.tabButtons(in: 0, source: .browserTabStrip) { (element: Int) in
            reads += 1
            return TabStripSearch.Node(role: "AXGroup", subrole: nil, children: [element + 1, element + 2])
        }
        #expect(found.isEmpty)
        #expect(reads <= TabStripSearch.maximumReads)
    }

    @Test(arguments: [
        ("com.brave.Browser", TabSource.browserTabStrip), ("com.brave.Browser.nightly", .browserTabStrip),
        ("com.google.Chrome", .browserTabStrip), ("com.apple.Safari", .browserTabStrip),
        ("com.apple.finder", .nativeTabBar), ("com.google.ChromeRemoteDesktop", .nativeTabBar),
    ])
    func sourceFollowsTheBundleIdentifier(identifier: String, source: TabSource) {
        #expect(TabSource(bundleIdentifier: identifier) == source)
    }

    @Test func anAppWithoutAnIdentifierIsReadForNativeTabs() {
        #expect(TabSource(bundleIdentifier: nil) == .nativeTabBar)
    }

    // MARK: - The list

    @Test func everyTabOfEveryWindowIsListedInOrderStartingOnTheCurrentOne() {
        let list = AppTabList.make(selectedTabs: [[false, true, false], [true, false]])

        #expect(
            list.entries == [
                .init(window: 0, tab: 0), .init(window: 0, tab: 1), .init(window: 0, tab: 2),
                .init(window: 1, tab: 0), .init(window: 1, tab: 1),
            ])
        #expect(list.initialIndex == 1)
    }

    @Test func aWindowWithNoReadableTabIsListedAsAWindow() {
        let list = AppTabList.make(selectedTabs: [[], [true]])
        #expect(list.entries == [.init(window: 0, tab: nil), .init(window: 1, tab: 0)])
        #expect(list.initialIndex == 0, "the window in front, never a tab of the one behind it")
        #expect(AppTabList.make(selectedTabs: []).entries.isEmpty)
    }

    @Test(arguments: [
        ("Inbox - Memory usage - 14.4 MB", "Inbox"),
        ("Caixa de entrada - Uso de memória - 1,2 GB", "Caixa de entrada"),
        ("Inbox", "Inbox"),
        ("Report - Final - 2026", "Report - Final - 2026"),
        ("Disk - 15 MB", "Disk - 15 MB"),
    ])
    func chromiumMemoryNoteIsLeftOutOfTheTitle(title: String, expected: String) {
        #expect(AppTabList.title(fromAccessibilityTitle: title) == expected)
    }

    // MARK: - Session

    @Test func theListOpensOnTheCurrentTabAndDismissingItOnlyCancels() {
        var state = SwitcherState()
        let scope = SwitcherScope.applicationTabs(pid: 7)

        #expect(state.openPersistent(itemCount: 5, scope: scope, selecting: 3) == .show(selectedIndex: 3))
        #expect(state.phase == .sticky)
        #expect(state.scope == scope)
        #expect(state.escape() == .cancel)
        #expect(state.scope == .allWindows, "the next switcher session lists windows")
    }

    @Test func aTabsListNeverCloses() {
        var state = SwitcherState()
        _ = state.openPersistent(itemCount: 3, scope: .applicationTabs(pid: 7), selecting: 0)

        #expect(state.deleteKey() == .none)
        #expect(state.closeRequested(index: 1) == .none)
        #expect(state.phase == .sticky, "the list stays open")
    }

    @Test func onlyTheTabsListIsFixedToList() {
        #expect(SwitcherScope.applicationTabs(pid: 7).fixedStyle == .list)
        #expect(SwitcherScope.allWindows.fixedStyle == nil)
        #expect(SwitcherScope.application(pid: 7).fixedStyle == nil)
        #expect(SwitcherScope.applicationTabs(pid: 7).includes(processID: 7))
        #expect(!SwitcherScope.applicationTabs(pid: 7).includes(processID: 8))
    }

    // MARK: - Preferences

    private static let chord = PersistentShortcut(keyCode: 17, modifiers: [.maskControl, .maskAlternate])

    @Test func theListIsOffWithNoShortcutByDefault() throws {
        let suite = try TestDefaults()
        defer { suite.remove() }
        let preferences = Preferences(defaults: suite.defaults)

        #expect(!preferences.appTabsEnabled)
        #expect(preferences.appTabsShortcut == nil)
        preferences.appTabsShortcut = Self.chord
        #expect(preferences.activeAppTabsShortcut == nil, "a recorded chord does nothing while the list is off")
        preferences.appTabsEnabled = true
        #expect(preferences.activeAppTabsShortcut == Self.chord)
    }

    @Test func bothSettingsSurviveAReloadAndRestoreDefaultsResetsThem() throws {
        let suite = try TestDefaults()
        defer { suite.remove() }
        let preferences = Preferences(defaults: suite.defaults)
        preferences.appTabsEnabled = true
        preferences.appTabsShortcut = Self.chord
        #expect(Preferences(defaults: suite.defaults).activeAppTabsShortcut == Self.chord)

        preferences.restoreDefaults()

        let restored = Preferences(defaults: suite.defaults)
        #expect(!restored.appTabsEnabled)
        #expect(restored.appTabsShortcut == nil)
    }

    /// A stored chord another shortcut holds could never fire: that shortcut keeps it.
    @Test(arguments: [
        PersistentShortcut.optionTab,
        PersistentShortcut(keyCode: KeyCode.tab, modifiers: .maskCommand),
        PersistentShortcut(keyCode: KeyCode.grave, modifiers: .maskCommand),
    ])
    func aStoredChordOfAnotherShortcutLoadsUnassigned(taken: PersistentShortcut) throws {
        let suite = try TestDefaults()
        defer { suite.remove() }
        suite.defaults.set(taken.encoded, forKey: Preferences.Key.appTabsShortcut.rawValue)

        let preferences = Preferences(defaults: suite.defaults)

        #expect(preferences.appTabsShortcut == nil)
        #expect(preferences.persistentShortcut == .optionTab)
        #expect(preferences.currentAppShortcut == .commandGrave)
        #expect(suite.defaults.string(forKey: Preferences.Key.appTabsShortcut.rawValue)?.isEmpty == true)
    }

    @Test func theTwoRecordedShortcutsRejectEachOther() {
        let chord = Self.chord
        #expect(chord.validate(against: .commandTab, other: .openWindowHop(chord)) == .conflictsWithOpenWindowHop)
        #expect(chord.validate(against: .commandTab, other: .appTabs(chord)) == .conflictsWithAppTabsShortcut)
        #expect(chord.validate(against: .commandTab, other: .openWindowHop(nil)) == nil)
        #expect(chord.validate(against: .commandTab, other: .openWindowHop(.optionTab)) == nil)
    }

    @Test func storedValueValidity() {
        #expect(PreferencesKeyMigration.isValid(true, for: .appTabsEnabled))
        #expect(PreferencesKeyMigration.isValid("", for: .appTabsShortcut))
        #expect(PreferencesKeyMigration.isValid(Self.chord.encoded, for: .appTabsShortcut))
        #expect(!PreferencesKeyMigration.isValid("chord", for: .appTabsShortcut))
    }
}
