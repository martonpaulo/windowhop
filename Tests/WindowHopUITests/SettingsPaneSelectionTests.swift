import AppKit
import Testing
import WindowHopTestSupport

@testable import WindowHopUI

extension SharedAppState {
    /// The app menu's About item opens Settings › About, WindowHop's one About
    /// surface. Selecting a pane that way is remembered like a click on it, and
    /// a plain show keeps whichever pane was last selected.
    @MainActor
    final class SettingsPaneSelectionTests {
        private var autosaveName = ""
        private var windows: [NSWindow] = []
        private var isolated: IsolatedPreferences!

        init() throws {
            _ = NSApplication.shared
            isolated = try IsolatedPreferences()
            autosaveName = "WindowHopSettingsPaneTest-\(UUID().uuidString)"
        }

        isolated deinit {
            for window in windows {
                window.setFrameAutosaveName("")
                window.close()
            }
            windows = []
            isolated.remove()
            isolated = nil
            UserDefaults.standard.removeObject(forKey: "NSWindow Frame \(autosaveName)")
        }

        private func makeController() -> SettingsWindowController {
            SettingsWindowController(
                dependencies: isolated.settingsDependencies,
                registerOwnWindow: { _ in },
                frameAutosaveName: autosaveName)
        }

        private func prepare(
            _ controller: SettingsWindowController,
            selecting pane: SettingsPane?
        ) throws -> SettingsTabViewController {
            let window = controller.preparedWindow(selecting: pane)
            windows.append(window)
            return try #require(window.contentViewController as? SettingsTabViewController)
        }

        /// Diagnostics sits between Appearance and About (#157), and its pane is
        /// the one controller that listens to the engine only while on screen.
        @Test func diagnosticsPaneIsBeforeAboutAndListensOnlyWhileShown() throws {
            let tabs = try prepare(makeController(), selecting: .diagnostics)
            #expect(tabs.selectedPane == .diagnostics)
            let identifiers = tabs.tabViewItems.compactMap { $0.identifier as? String }
            #expect(identifiers.suffix(3) == ["appearance", "diagnostics", "about"])
            let controllers = tabs.tabViewItems.map(\.viewController)
            #expect(controllers.filter { $0 is ListeningPaneController }.count == 1)
            #expect(tabs.tabViewItems[tabs.selectedTabViewItemIndex].viewController is ListeningPaneController)
        }

        @Test func aboutEntryPointSelectsAndRemembersTheAboutPane() throws {
            let controller = makeController()
            let tabs = try prepare(controller, selecting: .about)
            #expect(tabs.selectedPane == .about)
            #expect(isolated.defaults.string(forKey: "settingsSelectedPaneIdentifier") == "about")
        }

        /// The debug harness shows every pane over its own settings. In a packaged
        /// build the standard domain is the person's own, and it was written (#205).
        @Test func showingAPaneNeverTouchesTheStandardDomain() throws {
            let key = "settingsSelectedPaneIdentifier"
            let before = UserDefaults.standard.object(forKey: key)
            UserDefaults.standard.set("switcher", forKey: key)
            defer { UserDefaults.standard.set(before, forKey: key) }
            let tabs = try prepare(makeController(), selecting: nil)
            #expect(tabs.selectedPane == .general, "the saved pane of another domain is not read")
            for pane in SettingsPane.allCases { tabs.select(pane) }
            #expect(UserDefaults.standard.string(forKey: key) == "switcher")
        }

        @Test func aboutEntryPointSwitchesAnAlreadyOpenWindow() throws {
            let controller = makeController()
            #expect(try prepare(controller, selecting: nil).selectedPane == .general)
            #expect(try prepare(controller, selecting: .about).selectedPane == .about)
        }

        @Test func aPaneSavedByTwoPointZeroOpensWhereItsControlsMoved() throws {
            isolated.preferences.settingsPaneIdentifier = "windows"
            #expect(try prepare(makeController(), selecting: nil).selectedPane == .switcher)
        }

        @Test func aSavedAppearancePaneReopensOnAppearance() throws {
            isolated.preferences.settingsPaneIdentifier = "appearance"
            #expect(try prepare(makeController(), selecting: nil).selectedPane == .appearance)
        }

        @Test func plainShowKeepsTheLastSelectedPane() throws {
            let controller = makeController()
            _ = try prepare(controller, selecting: .about)
            #expect(try prepare(controller, selecting: nil).selectedPane == .about)
        }
    }
}
