import AppKit
import Testing
import WindowHopTestSupport

@testable import WindowHopCore
@testable import WindowHopKit

extension SharedAppState {
    /// The menu bar item's menu, exercised without creating an `NSStatusItem`:
    /// its contents must not depend on whether the updater started before or
    /// after the menu was built, and refreshing it must never duplicate items.
    @MainActor
    final class StatusItemMenuTests {
        private let suite: TestDefaults
        private var preferences: Preferences!
        private var accessibilityGranted = true
        private var updaterAvailable = false
        private var canCheck = false
        private var controller: StatusItemController!

        init() throws {
            suite = try TestDefaults()
            preferences = Preferences(defaults: suite.defaults)
            accessibilityGranted = true
            updaterAvailable = false
            canCheck = false
            controller = StatusItemController(
                preferences: preferences,
                accessibilityGranted: { [unowned self] in self.accessibilityGranted },
                updaterAvailable: { [unowned self] in self.updaterAvailable },
                canCheckForUpdates: { [unowned self] in self.canCheck },
                actions: StatusItemController.Actions(
                    openAccessibilitySetup: {},
                    openSettings: {},
                    checkForUpdates: {}))
        }

        isolated deinit {
            controller = nil
            suite.remove()
        }

        private func updateItem(in menu: NSMenu) -> NSMenuItem? {
            menu.items.first { $0.title == "Check for Updates…" }
        }

        @Test func updateCommandAppearsWhenUpdaterStartsAfterMenuWasBuilt() throws {
            let menu = controller.makeMenu()
            controller.refresh(menu)
            #expect(updateItem(in: menu)?.isHidden == true)

            updaterAvailable = true
            canCheck = true
            // what AppKit does when the menu opens
            menu.delegate?.menuNeedsUpdate?(menu)

            let item = try #require(updateItem(in: menu))
            #expect(!item.isHidden)
            #expect(controller.validateMenuItem(item))
        }

        @Test func updateCommandHiddenWithoutUpdater() {
            let menu = controller.makeMenu()
            controller.refresh(menu)
            #expect(updateItem(in: menu)?.isHidden == true)
        }

        @Test func updateCommandDisabledWhileSparkleCannotCheck() throws {
            updaterAvailable = true
            canCheck = false
            let menu = controller.makeMenu()
            controller.refresh(menu)
            let item = try #require(updateItem(in: menu))
            #expect(!item.isHidden)
            #expect(!controller.validateMenuItem(item))
        }

        @Test func repeatedRefreshNeverDuplicatesItems() {
            updaterAvailable = true
            let menu = controller.makeMenu()
            let countBefore = menu.items.count
            for _ in 0..<3 { controller.refresh(menu) }
            #expect(menu.items.count == countBefore)
            #expect(menu.items.filter { $0.title == "Check for Updates…" }.count == 1)
            #expect(menu.items.filter { $0.title == toggleTitle }.count == 1)
        }

        // MARK: - Shared menu bar standard (#162)

        private var toggleTitle: String { StatusItemState.toggleTitle(shortcut: preferences.shortcut) }

        @Test func toggleKeepsOneTitleAndShowsStateByCheckmark() throws {
            let menu = controller.makeMenu()
            preferences.switcherEnabled = false
            controller.refresh(menu)
            let item = try #require(menu.items.first { $0.title == "Switch Windows with ⌘⇥" })
            #expect(item.state == .off)
            preferences.switcherEnabled = true
            controller.refresh(menu)
            #expect(item.title == "Switch Windows with ⌘⇥")
            #expect(item.state == .on)
            #expect(!menu.items.contains { ["Enable", "Disable"].contains($0.title) })
        }

        @Test func toggleTitleFollowsTheRecordedShortcut() {
            let menu = controller.makeMenu()
            preferences.shortcut = .optionTab
            controller.refresh(menu)
            #expect(menu.items.contains { $0.title == "Switch Windows with ⌥⇥" })
        }

        /// Visible rows with each separator as "|", so the groups and their order show.
        private func visibleLayout(_ menu: NSMenu) -> [String] {
            menu.items.filter { !$0.isHidden }.map { $0.isSeparatorItem ? "|" : $0.title }
        }

        @Test func groupsFollowTheStandardOrder() {
            updaterAvailable = true
            accessibilityGranted = false
            let menu = controller.makeMenu()
            controller.refresh(menu)
            #expect(
                visibleLayout(menu) == [
                    "Accessibility access is off", "Open Accessibility Settings…", "|",
                    toggleTitle, "|",
                    "Check for Updates…", "Settings…", "|",
                    "Quit WindowHop",
                ])
        }

        @Test func settingsAndQuitShowTheirKeyEquivalentsAndNoItemHasAnImage() throws {
            let menu = controller.makeMenu()
            controller.refresh(menu)
            let settings = try #require(menu.items.first { $0.title == "Settings…" })
            #expect(settings.keyEquivalent == "," && settings.keyEquivalentModifierMask == .command)
            let quit = try #require(menu.items.first { $0.title == "Quit WindowHop" })
            #expect(quit.keyEquivalent == "q" && quit.keyEquivalentModifierMask == .command)
            // macOS 27 SDK and later; the menu hides every item's image there
            #if compiler(>=6.4)
                if #available(macOS 27, *) {
                    #expect(menu.items.allSatisfy { $0.preferredImageVisibility == .hidden })
                }
            #endif
        }

        // MARK: - State presentation (#63)

        private func visibleTitles(_ menu: NSMenu) -> [String] {
            menu.items.filter { !$0.isHidden && !$0.isSeparatorItem }.map(\.title)
        }

        @Test func activeStateShowsNoStatusRow() {
            let menu = controller.makeMenu()
            controller.refresh(menu)
            #expect(visibleTitles(menu) == [toggleTitle, "Settings…", "Quit WindowHop"])
            #expect(menu.items.first { !$0.isHidden }?.isSeparatorItem == false)
        }

        /// Paused is the unchecked toggle, not a problem row: nothing needs the person.
        @Test func pausedStateShowsNoProblemRow() {
            preferences.switcherEnabled = false
            let menu = controller.makeMenu()
            controller.refresh(menu)
            #expect(visibleTitles(menu) == [toggleTitle, "Settings…", "Quit WindowHop"])
            #expect(menu.items.first { !$0.isHidden }?.isSeparatorItem == false)
        }

        @Test func missingAccessibilityOffersSetup() throws {
            accessibilityGranted = false
            let menu = controller.makeMenu()
            controller.refresh(menu)
            #expect(
                Array(visibleTitles(menu).prefix(2)) == ["Accessibility access is off", "Open Accessibility Settings…"])
            let problemRow = try #require(menu.items.first { $0.title == "Accessibility access is off" })
            #expect(problemRow.action == nil)

            // granting access removes the status rows on the next refresh
            accessibilityGranted = true
            controller.refresh(menu)
            #expect(visibleTitles(menu) == [toggleTitle, "Settings…", "Quit WindowHop"])
        }

        @Test func buttonLabelCarriesState() {
            let button = NSButton()
            controller.refreshButton(button)
            #expect(button.image?.accessibilityDescription == "WindowHop")

            preferences.switcherEnabled = false
            controller.refreshButton(button)
            #expect(button.image?.accessibilityDescription == StatusItemState.paused.accessibilityLabel)

            accessibilityGranted = false
            controller.refreshButton(button)
            #expect(
                button.image?.accessibilityDescription == StatusItemState.accessibilityRequired.accessibilityLabel)
        }

        @Test func settingsAndQuitAlwaysPresent() {
            let menu = controller.makeMenu()
            controller.refresh(menu)
            #expect(menu.items.contains { $0.title == "Settings…" && !$0.isHidden })
            #expect(menu.items.last?.title == "Quit WindowHop")
        }
    }
}
