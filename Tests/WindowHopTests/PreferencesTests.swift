import Foundation
import Observation
import Testing
import WindowHopTestSupport

@testable import WindowHopCore
@testable import WindowHopKit

extension SharedAppState {
    @MainActor
    final class PreferencesTests {
        private let suite: TestDefaults
        private var suiteName: String { suite.suiteName }
        private var defaults: UserDefaults { suite.defaults }
        private var preferences: Preferences!
        /// Suites made by `unregisteredDefaults()`, removed with the test.
        private var unregisteredSuites: [TestDefaults] = []

        init() throws {
            suite = try TestDefaults()
            preferences = Preferences(defaults: suite.defaults)
        }

        isolated deinit {
            suite.remove()
            for suite in unregisteredSuites { suite.remove() }
        }

        @Test func defaultValues() {
            #expect(preferences.switcherEnabled)
            #expect(!preferences.launchAtLogin)
            #expect(preferences.shortcut == .commandTab)
            #expect(preferences.persistentShortcut == .optionTab)
            #expect(preferences.appearanceMode == .appIcons)
            #expect(preferences.expandedPreviewDelay == .threeSeconds)
            #expect(preferences.expandedPreviewDelay.duration == 3)
            #expect(preferences.switcherRevealDelay == .milliseconds150)
            #expect(preferences.switcherDisplayPlacement == .allDisplays)
            #expect(preferences.switcherDisplayID == nil)
            #expect(preferences.includeOtherSpaces)
            #expect(preferences.includeOtherDisplays)
            #expect(!preferences.includeMinimizedWindows)
            #expect(!preferences.includeHiddenApplicationWindows)
            #expect(!preferences.includePictureInPictureWindows)
            #expect(!preferences.showTabCounts)
            #expect(!preferences.showMenuBarItem)
            #expect(!preferences.showDockIcon)
            #expect(preferences.automaticUpdateChecks)
            #expect(!preferences.firstLaunchCompleted)
        }

        /// List is a third value of the style setting (#147): it round-trips,
        /// sits third in the picker, and an unknown stored value reads as App
        /// Icons without being overwritten, so an older build keeps `list`.
        @Test func listStyleRoundTripsAndAnUnknownStyleIsKept() {
            #expect(AppearanceMode.allCases == [.appIcons, .windowPreviews, .list])
            preferences.appearanceMode = .list
            #expect(Preferences(defaults: defaults).appearanceMode == .list)
            #expect(defaults.string(forKey: Preferences.Key.appearanceMode.rawValue) == "list")

            defaults.set("futureStyle", forKey: Preferences.Key.appearanceMode.rawValue)
            #expect(Preferences(defaults: defaults).appearanceMode == .appIcons)
            #expect(defaults.string(forKey: Preferences.Key.appearanceMode.rawValue) == "futureStyle")

            preferences.appearanceMode = .list
            preferences.restoreDefaults()
            #expect(preferences.appearanceMode == .appIcons)
        }

        @Test func roundTrip() {
            preferences.switcherEnabled = false
            preferences.launchAtLogin = true
            preferences.shortcut = .optionTab
            preferences.persistentShortcut = PersistentShortcut(
                keyCode: KeyCode.space, modifiers: [.maskAlternate])
            preferences.appearanceMode = .windowPreviews
            preferences.expandedPreviewDelay = .fiveSeconds
            preferences.switcherRevealDelay = .milliseconds300
            preferences.switcherDisplayPlacement = .specificDisplay
            preferences.switcherDisplayID = "UUID-EXTERNAL"
            preferences.includeOtherSpaces = false
            preferences.includeOtherDisplays = false
            preferences.includeMinimizedWindows = true
            preferences.includeHiddenApplicationWindows = true
            preferences.includePictureInPictureWindows = true
            preferences.showTabCounts = false
            preferences.showMenuBarItem = true
            preferences.showDockIcon = true
            preferences.automaticUpdateChecks = false
            preferences.firstLaunchCompleted = true

            let restored = Preferences(defaults: defaults)

            #expect(!restored.switcherEnabled)
            #expect(restored.launchAtLogin)
            #expect(restored.shortcut == .optionTab)
            #expect(restored.persistentShortcut == preferences.persistentShortcut)
            #expect(restored.appearanceMode == .windowPreviews)
            #expect(restored.expandedPreviewDelay == .fiveSeconds)
            #expect(restored.switcherRevealDelay == .milliseconds300)
            #expect(restored.switcherDisplayPlacement == .specificDisplay)
            #expect(restored.switcherDisplayID == "UUID-EXTERNAL")
            #expect(!restored.includeOtherSpaces)
            #expect(!restored.includeOtherDisplays)
            #expect(restored.includeMinimizedWindows)
            #expect(restored.includeHiddenApplicationWindows)
            #expect(restored.includePictureInPictureWindows)
            #expect(!restored.showTabCounts)
            #expect(restored.showMenuBarItem)
            #expect(restored.showDockIcon)
            #expect(!restored.automaticUpdateChecks)
            #expect(restored.firstLaunchCompleted)
        }

        @Test func loadsValuesPersistedByEarlierVersionsWithoutDataLoss() {
            let openShortcut = PersistentShortcut(
                keyCode: KeyCode.space, modifiers: [.maskAlternate])
            defaults.set(false, forKey: Preferences.Key.switcherEnabled.rawValue)
            defaults.set(
                ShortcutSpec.optionTab.rawValue,
                forKey: Preferences.Key.shortcut.rawValue)
            defaults.set(
                openShortcut.encoded,
                forKey: Preferences.Key.persistentShortcut.rawValue)
            defaults.set(
                AppearanceMode.windowPreviews.rawValue,
                forKey: Preferences.Key.appearanceMode.rawValue)
            defaults.set(false, forKey: Preferences.Key.showTabCounts.rawValue)
            defaults.set(true, forKey: Preferences.Key.showMenuBarItem.rawValue)

            let migrated = Preferences(defaults: defaults)

            #expect(!migrated.switcherEnabled)
            #expect(migrated.shortcut == .optionTab)
            #expect(migrated.persistentShortcut == openShortcut)
            #expect(migrated.appearanceMode == .windowPreviews)
            #expect(
                migrated.expandedPreviewDelay == .threeSeconds,
                "existing users inherit the documented three-second default")
            #expect(!migrated.includeMinimizedWindows)
            #expect(!migrated.includeHiddenApplicationWindows)
            #expect(!migrated.includePictureInPictureWindows)
            #expect(!migrated.showTabCounts)
            #expect(migrated.showMenuBarItem)
        }

        @Test func corruptShortcutFallsBackToCommandTab() {
            defaults.set("garbage", forKey: Preferences.Key.shortcut.rawValue)
            #expect(Preferences(defaults: defaults).shortcut == .commandTab)
        }

        @Test func corruptAppearanceAndBooleanValuesFallBackToDocumentedDefaults() {
            defaults.set("obsolete-mode", forKey: Preferences.Key.appearanceMode.rawValue)
            defaults.set("obsolete-delay", forKey: Preferences.Key.expandedPreviewDelay.rawValue)
            defaults.set("obsolete-delay", forKey: Preferences.Key.switcherRevealDelay.rawValue)
            defaults.set("not-a-boolean", forKey: Preferences.Key.includeOtherSpaces.rawValue)
            defaults.set(
                "not-a-boolean",
                forKey: Preferences.Key.includeMinimizedWindows.rawValue)
            defaults.set("not-a-boolean", forKey: Preferences.Key.showMenuBarItem.rawValue)

            let restored = Preferences(defaults: defaults)

            #expect(restored.appearanceMode == .appIcons)
            #expect(restored.expandedPreviewDelay == .threeSeconds)
            #expect(restored.switcherRevealDelay == .milliseconds150)
            #expect(restored.includeOtherSpaces)
            #expect(!restored.includeMinimizedWindows)
            #expect(!restored.showMenuBarItem)
        }

        @Test func corruptPersistentShortcutRestoresUnassignedDefault() {
            defaults.set("broken-shortcut", forKey: Preferences.Key.persistentShortcut.rawValue)
            #expect(Preferences(defaults: defaults).persistentShortcut == .optionTab)
        }

        @Test func expandedPreviewDelayPresetsAvoidRawMillisecondsInSettings() {
            #expect(ExpandedPreviewDelay.off.duration == nil)
            #expect(ExpandedPreviewDelay.oneSecond.duration == 1)
            #expect(ExpandedPreviewDelay.twoSeconds.duration == 2)
            #expect(ExpandedPreviewDelay.threeSeconds.duration == 3)
            #expect(ExpandedPreviewDelay.fiveSeconds.duration == 5)
            #expect(
                ExpandedPreviewDelay.allCases.map(\.displayName) == [
                    "Off", "1 second", "2 seconds", "3 seconds", "5 seconds",
                ])
        }

        @Test func onlyWindowPreviewsSupportsTheExpandedPreview() {
            #expect(!AppearanceMode.appIcons.supportsExpandedPreview)
            #expect(AppearanceMode.windowPreviews.supportsExpandedPreview)
        }

        @Test func changingTheAppearanceModeKeepsTheChosenExpandedPreviewDelay() {
            preferences.expandedPreviewDelay = .fiveSeconds
            preferences.appearanceMode = .windowPreviews
            preferences.appearanceMode = .appIcons
            preferences.appearanceMode = .windowPreviews
            #expect(Preferences(defaults: defaults).expandedPreviewDelay == .fiveSeconds)
        }

        /// Observation notifies once per assignment (at `willSet`, before the value
        /// changes), and an unrelated assignment does not notify at all. Each
        /// tracking call observes one change, so the test re-arms it.
        @Test func expandedPreviewDelayNotifiesObserversOncePerAssignment() {
            let changes = ChangeCounter()
            observeNextChange(changes) { _ = self.preferences.expandedPreviewDelay }
            preferences.switcherRevealDelay = .off
            #expect(changes.count == 0)

            preferences.expandedPreviewDelay = .oneSecond
            #expect(changes.count == 1)
            observeNextChange(changes) { _ = self.preferences.expandedPreviewDelay }
            preferences.expandedPreviewDelay = .fiveSeconds
            #expect(changes.count == 2)

            #expect(preferences.expandedPreviewDelay == .fiveSeconds)
            #expect(Preferences(defaults: defaults).expandedPreviewDelay == .fiveSeconds)
        }

        /// The default moved from 100 to 150 ms; a person who chose 100 ms keeps it (#195).
        @Test func aStoredRevealDelayOutlivesTheNewDefault() {
            #expect(preferences.switcherRevealDelay == .milliseconds150)
            defaults.set("milliseconds100", forKey: Preferences.Key.switcherRevealDelay.rawValue)
            #expect(Preferences(defaults: defaults).switcherRevealDelay == .milliseconds100)
        }

        @Test func switcherRevealDelayNotifiesObserversOncePerAssignment() {
            let changes = ChangeCounter()
            observeNextChange(changes) { _ = self.preferences.switcherRevealDelay }

            preferences.switcherRevealDelay = .off
            #expect(changes.count == 1)
            observeNextChange(changes) { _ = self.preferences.switcherRevealDelay }
            preferences.switcherRevealDelay = .milliseconds500
            #expect(changes.count == 2)

            #expect(Preferences(defaults: defaults).switcherRevealDelay == .milliseconds500)
        }

        /// Settings binds every control through `@Bindable`, so every persisted
        /// property must be observable, not only the two above.
        @Test func everyConfigurablePreferenceIsObservable() {
            let changes = ChangeCounter()
            observeNextChange(changes) {
                _ = self.preferences.switcherEnabled
                _ = self.preferences.shortcut
                _ = self.preferences.persistentShortcut
                _ = self.preferences.appearanceMode
                _ = self.preferences.showTabCounts
                _ = self.preferences.includeOtherSpaces
                _ = self.preferences.showMenuBarItem
                _ = self.preferences.showDockIcon
                _ = self.preferences.automaticUpdateChecks
            }
            preferences.showDockIcon = true
            #expect(changes.count == 1)
        }

        @Test func legacyNavigationDelayMigratesToExpandedPreviewPreset() {
            defaults.removeObject(forKey: Preferences.Key.expandedPreviewDelay.rawValue)
            defaults.set("long", forKey: Preferences.Key.navigationPreviewDelay.rawValue)

            #expect(Preferences(defaults: defaults).expandedPreviewDelay == .fiveSeconds)
        }

        @Test func windowFilterChangesPublishRuntimeRefresh() async {
            await confirmation("window filters did change") { changed in
                // queue: nil delivers synchronously on the posting thread, this test's own
                let observer = NotificationCenter.default.addObserver(
                    forName: Preferences.windowFiltersDidChange,
                    object: preferences,
                    queue: nil
                ) { _ in changed() }
                defer { NotificationCenter.default.removeObserver(observer) }
                preferences.includePictureInPictureWindows = true
            }
        }

        @Test func explicitlyClearedPersistentShortcutSurvivesUpgrade() {
            defaults.set("", forKey: Preferences.Key.persistentShortcut.rawValue)
            #expect(Preferences(defaults: defaults).persistentShortcut == nil)
        }

        // MARK: - Launch at login default migration

        @Test func upgradedInstallKeepsOldLaunchAtLoginDefault() throws {
            let (upgradedDefaults, suite) = try unregisteredDefaults()
            upgradedDefaults.set(true, forKey: Preferences.Key.firstLaunchCompleted.rawValue)

            let upgraded = Preferences(defaults: upgradedDefaults)

            #expect(upgraded.launchAtLogin, "the installation accepted the old On default")
            #expect((stored(.launchAtLogin, in: suite) as? Bool) == true)
        }

        @Test func newInstallDefaultsLaunchAtLoginOff() throws {
            let (newDefaults, suite) = try unregisteredDefaults()

            let fresh = Preferences(defaults: newDefaults)

            #expect(!fresh.launchAtLogin)
            #expect(stored(.launchAtLogin, in: suite) == nil)
        }

        @Test func storedLaunchAtLoginChoiceSurvivesUpgrade() throws {
            for choice in [false, true] {
                let (upgradedDefaults, suite) = try unregisteredDefaults()
                upgradedDefaults.set(true, forKey: Preferences.Key.firstLaunchCompleted.rawValue)
                upgradedDefaults.set(choice, forKey: Preferences.Key.launchAtLogin.rawValue)

                let upgraded = Preferences(defaults: upgradedDefaults)

                #expect(upgraded.launchAtLogin == choice)
                #expect((stored(.launchAtLogin, in: suite) as? Bool) == choice)
            }
        }

        @Test func launchAtLoginMigrationIsIdempotent() throws {
            let (upgradedDefaults, suite) = try unregisteredDefaults()
            upgradedDefaults.set(true, forKey: Preferences.Key.firstLaunchCompleted.rawValue)
            _ = Preferences(defaults: upgradedDefaults)
            let migrated = UserDefaults.standard.persistentDomain(forName: suite) as NSDictionary?

            let again = Preferences(defaults: try #require(unregisteredSuites.last).reopen())

            #expect(again.launchAtLogin)
            #expect(
                (UserDefaults.standard.persistentDomain(forName: suite) as NSDictionary?) == migrated)
        }

        // MARK: - Open WindowHop shortcut pair loaded against the switcher shortcut

        private var storedPersistentShortcut: Any? {
            defaults.persistentDomain(forName: suiteName)?[
                Preferences.Key.persistentShortcut.rawValue]
        }

        private func tapState(for loaded: Preferences) -> EventTapInterceptionState {
            EventTapInterceptionState(
                mode: .watching,
                holdModifier: loaded.shortcut.holdModifier,
                persistentShortcut: loaded.persistentShortcut)
        }

        /// A new suite in the state of a fresh app launch. The registration domain
        /// is process-wide, so defaults registered by earlier `Preferences` in this
        /// test process would answer for keys the suite never stored; the app has
        /// exactly one `Preferences`, whose migrations read before it registers.
        private func unregisteredDefaults() throws -> (UserDefaults, String) {
            let suite = try TestDefaults()
            unregisteredSuites.append(suite)
            let clean = suite.defaults
            let registration = UserDefaults.registrationDomain
            var registered = clean.volatileDomain(forName: registration)
            for key in Preferences.defaultValues.keys { registered.removeValue(forKey: key) }
            clean.setVolatileDomain(registered, forName: registration)
            return (clean, suite.suiteName)
        }

        private func stored(_ key: Preferences.Key, in suite: String) -> Any? {
            UserDefaults.standard.persistentDomain(forName: suite)?[key.rawValue]
        }

        @Test func legacyOptionTabSwitcherWithoutStoredOpenShortcutLoadsUnassigned() throws {
            let (legacy, suite) = try unregisteredDefaults()
            legacy.set(ShortcutSpec.optionTab.rawValue, forKey: Preferences.Key.shortcut.rawValue)

            let loaded = Preferences(defaults: legacy)

            #expect(loaded.shortcut == .optionTab)
            #expect(loaded.persistentShortcut == nil)
            #expect((stored(.persistentShortcut, in: suite) as? String) == "")
            var state = tapState(for: loaded)
            #expect(
                state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskAlternate)
                    == EventTapDecision(disposition: .consume, input: .trigger(backward: false)))
            // stable across launches, even after the switcher moves back to ⌘Tab
            loaded.shortcut = .commandTab
            #expect(Preferences(defaults: legacy).persistentShortcut == nil)
        }

        @Test func legacyCommandTabSwitcherStillReceivesOpenDefault() throws {
            let (legacy, suite) = try unregisteredDefaults()
            legacy.set(ShortcutSpec.commandTab.rawValue, forKey: Preferences.Key.shortcut.rawValue)

            let loaded = Preferences(defaults: legacy)

            #expect(loaded.persistentShortcut == .optionTab)
            #expect(
                stored(.persistentShortcut, in: suite) == nil,
                "a compatible installation keeps following the registered default")
            var state = tapState(for: loaded)
            #expect(
                state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskAlternate)
                    == EventTapDecision(disposition: .consume, input: .openPersistent))
        }

        @Test func explicitlyClearedOpenShortcutStaysClearedWithAnySwitcher() {
            for spec in ShortcutSpec.allCases {
                defaults.set(spec.rawValue, forKey: Preferences.Key.shortcut.rawValue)
                defaults.set("", forKey: Preferences.Key.persistentShortcut.rawValue)

                let loaded = Preferences(defaults: defaults)

                #expect(loaded.persistentShortcut == nil, "\(spec)")
                #expect((storedPersistentShortcut as? String) == "", "\(spec)")
            }
        }

        @Test func validCustomPairIsPreserved() {
            let optionSpace = PersistentShortcut(keyCode: KeyCode.space, modifiers: [.maskAlternate])
            defaults.set(ShortcutSpec.optionTab.rawValue, forKey: Preferences.Key.shortcut.rawValue)
            defaults.set(optionSpace.encoded, forKey: Preferences.Key.persistentShortcut.rawValue)

            let loaded = Preferences(defaults: defaults)

            #expect(loaded.persistentShortcut == optionSpace)
            #expect((storedPersistentShortcut as? String) == optionSpace.encoded)
            var state = tapState(for: loaded)
            #expect(
                state.decide(type: .keyDown, keyCode: KeyCode.space, flags: .maskAlternate)
                    == EventTapDecision(disposition: .consume, input: .openPersistent))
        }

        @Test func storedConflictingOpenShortcutLoadsUnassigned() {
            let controlTab = PersistentShortcut(keyCode: KeyCode.tab, modifiers: [.maskControl])
            defaults.set(ShortcutSpec.controlTab.rawValue, forKey: Preferences.Key.shortcut.rawValue)
            defaults.set(controlTab.encoded, forKey: Preferences.Key.persistentShortcut.rawValue)

            let loaded = Preferences(defaults: defaults)

            #expect(loaded.persistentShortcut == nil)
            #expect((storedPersistentShortcut as? String) == "")
            var state = tapState(for: loaded)
            #expect(
                state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskControl)
                    == EventTapDecision(disposition: .consume, input: .trigger(backward: false)))
        }

        @Test func corruptOpenShortcutWithConflictingSwitcherLoadsUnassigned() {
            defaults.set(ShortcutSpec.optionTab.rawValue, forKey: Preferences.Key.shortcut.rawValue)
            defaults.set("broken-shortcut", forKey: Preferences.Key.persistentShortcut.rawValue)

            let loaded = Preferences(defaults: defaults)

            #expect(loaded.persistentShortcut == nil)
            #expect((storedPersistentShortcut as? String) == "")
        }

        @Test func defaultPairIsValid() {
            // Restore Defaults assigns both keys in Set order, so the pair itself
            // must be valid for any intermediate state to settle correctly
            #expect(
                Preferences.Defaults.persistentShortcut?.validate(
                    against: Preferences.Defaults.shortcut,
                    currentApp: Preferences.Defaults.currentAppShortcut) == nil)
        }

        // MARK: - Current-app shortcut (#138)

        private var storedCurrentAppShortcut: Any? {
            defaults.persistentDomain(forName: suiteName)?[
                Preferences.Key.currentAppShortcut.rawValue]
        }

        @Test func currentAppShortcutDefaultsToCommandGrave() {
            #expect(Preferences.Defaults.currentAppShortcut == .commandGrave)
            #expect(preferences.currentAppShortcut == .commandGrave)
        }

        @Test func currentAppShortcutRoundTripsAndOffSurvivesAReload() {
            preferences.currentAppShortcut = .controlGrave
            #expect(Preferences(defaults: defaults).currentAppShortcut == .controlGrave)
            preferences.currentAppShortcut = nil
            #expect((storedCurrentAppShortcut as? String) == "")
            #expect(Preferences(defaults: defaults).currentAppShortcut == nil)
        }

        @Test func currentAppShortcutIsObservable() {
            let changes = ChangeCounter()
            observeNextChange(changes) { _ = self.preferences.currentAppShortcut }
            preferences.currentAppShortcut = .optionGrave
            #expect(changes.count == 1)
        }

        @Test func upgradeWithOpenWindowHopOnCommandGraveKeepsItAndLoadsCurrentAppOff() throws {
            let (upgraded, suite) = try unregisteredDefaults()
            let commandGrave = PersistentShortcut(keyCode: KeyCode.grave, modifiers: .maskCommand)
            upgraded.set(commandGrave.encoded, forKey: Preferences.Key.persistentShortcut.rawValue)

            let loaded = Preferences(defaults: upgraded)

            #expect(loaded.persistentShortcut == commandGrave, "the existing shortcut is kept")
            #expect(loaded.currentAppShortcut == nil)
            #expect((stored(.currentAppShortcut, in: suite) as? String) == "")
            // stays Off even once Open WindowHop moves away from ⌘`
            loaded.persistentShortcut = .optionTab
            #expect(Preferences(defaults: upgraded).currentAppShortcut == nil)
        }

        @Test func upgradeWithoutAConflictTakesTheDefaultWithoutStoringIt() throws {
            let (upgraded, suite) = try unregisteredDefaults()
            upgraded.set(PersistentShortcut.optionTab.encoded, forKey: Preferences.Key.persistentShortcut.rawValue)

            #expect(Preferences(defaults: upgraded).currentAppShortcut == .commandGrave)
            #expect(stored(.currentAppShortcut, in: suite) == nil)
        }

        @Test func storedCustomCurrentAppShortcutIsKept() {
            defaults.set(CurrentAppShortcut.optionGrave.rawValue, forKey: Preferences.Key.currentAppShortcut.rawValue)
            #expect(Preferences(defaults: defaults).currentAppShortcut == .optionGrave)
        }

        @Test func storedConflictingPairKeepsOpenWindowHopAndRepairsCurrentApp() {
            let optionGrave = PersistentShortcut(keyCode: KeyCode.grave, modifiers: .maskAlternate)
            defaults.set(optionGrave.encoded, forKey: Preferences.Key.persistentShortcut.rawValue)
            defaults.set(CurrentAppShortcut.optionGrave.rawValue, forKey: Preferences.Key.currentAppShortcut.rawValue)

            let loaded = Preferences(defaults: defaults)

            #expect(loaded.persistentShortcut == optionGrave)
            #expect(loaded.currentAppShortcut == nil)
            #expect((storedCurrentAppShortcut as? String) == "")
        }

        @Test func unknownCurrentAppShortcutFallsBackToTheDefault() {
            defaults.set("commandSection", forKey: Preferences.Key.currentAppShortcut.rawValue)
            #expect(Preferences(defaults: defaults).currentAppShortcut == .commandGrave)
        }

        @Test func restoreDefaultsSetsCommandGrave() {
            preferences.currentAppShortcut = nil
            preferences.restoreDefaults()
            #expect(preferences.currentAppShortcut == .commandGrave)
            #expect(Preferences(defaults: defaults).currentAppShortcut == .commandGrave)
        }

        @Test func restoreDefaultsResetsEveryConfigurablePreferenceAndPreservesInternalState() {
            preferences.switcherEnabled = false
            preferences.launchAtLogin = !Preferences.Defaults.launchAtLogin
            preferences.shortcut = .controlTab
            preferences.persistentShortcut = nil
            preferences.appearanceMode = .windowPreviews
            preferences.expandedPreviewDelay = .off
            preferences.switcherRevealDelay = .off
            preferences.includeOtherSpaces = false
            preferences.includeOtherDisplays = false
            preferences.includeMinimizedWindows = true
            preferences.includeHiddenApplicationWindows = true
            preferences.includePictureInPictureWindows = true
            preferences.showTabCounts = true
            preferences.showMenuBarItem = true
            preferences.showDockIcon = true
            preferences.automaticUpdateChecks = false
            preferences.firstLaunchCompleted = true

            preferences.restoreDefaults()

            #expect(preferences.switcherEnabled)
            #expect(
                preferences.launchAtLogin == !Preferences.Defaults.launchAtLogin,
                "launch at login mirrors a system registration; reset leaves it")
            #expect(
                (stored(.launchAtLogin, in: suiteName) as? Bool) == !Preferences.Defaults.launchAtLogin)
            #expect(preferences.shortcut == .commandTab)
            #expect(preferences.persistentShortcut == .optionTab)
            #expect(preferences.appearanceMode == .appIcons)
            #expect(preferences.expandedPreviewDelay == .threeSeconds)
            #expect(preferences.switcherRevealDelay == .milliseconds150)
            #expect(preferences.switcherDisplayPlacement == .allDisplays)
            #expect(preferences.switcherDisplayID == nil)
            #expect(preferences.includeOtherSpaces)
            #expect(preferences.includeOtherDisplays)
            #expect(!preferences.includeMinimizedWindows)
            #expect(!preferences.includeHiddenApplicationWindows)
            #expect(!preferences.includePictureInPictureWindows)
            #expect(!preferences.showTabCounts)
            #expect(!preferences.showMenuBarItem)
            #expect(!preferences.showDockIcon)
            #expect(preferences.automaticUpdateChecks)
            #expect(
                preferences.firstLaunchCompleted,
                "Restore Defaults must not repeat first-run state")
        }

        @Test func invalidStoredPlacementFallsBackToTheDocumentedDefault() {
            defaults.set(
                "mirrored-onto-the-ceiling",
                forKey: Preferences.Key.switcherDisplayPlacement.rawValue)

            let restored = Preferences(defaults: defaults)

            #expect(restored.switcherDisplayPlacement == .allDisplays)
        }

        @Test func anUpgradeWithoutAStoredPlacementReceivesTheNewDefault() throws {
            // an installation that predates the preference has nothing in its
            // persistent domain and must land on All displays with no migration step
            let suite = try TestDefaults()
            defer { suite.remove() }
            let clean = suite.defaults
            #expect(
                suite.persistentDomain?[
                    Preferences.Key.switcherDisplayPlacement.rawValue] == nil)

            let restored = Preferences(defaults: clean)

            #expect(restored.switcherDisplayPlacement == .allDisplays)
            #expect(restored.switcherDisplayID == nil)
        }

        @Test func aChosenDisplaySurvivesBeingUnplugged() {
            // the id is the user's choice, not a cache of connected hardware: it is
            // kept verbatim so reconnecting the display restores the behavior
            preferences.switcherDisplayPlacement = .specificDisplay
            preferences.switcherDisplayID = "UUID-UNPLUGGED"

            let restored = Preferences(defaults: defaults)

            #expect(restored.switcherDisplayID == "UUID-UNPLUGGED")
        }

        @Test func clearingTheChosenDisplayPersistsAsNoChoice() {
            preferences.switcherDisplayID = "UUID-EXTERNAL"
            preferences.switcherDisplayID = nil

            #expect(Preferences(defaults: defaults).switcherDisplayID == nil)
        }

        @Test func everyNonInternalKeyParticipatesInRestoreDefaults() {
            let internalKeys: Set<Preferences.Key> = [
                .navigationPreviewDelay,
                .firstLaunchCompleted,
            ]
            // configurable, but a mirror of a macOS registration that reset must
            // not change; a future key still has to choose explicitly
            let systemMirroredKeys: Set<Preferences.Key> = [.launchAtLogin]
            #expect(
                Preferences.configurableKeys
                    == Set(Preferences.Key.allCases).subtracting(internalKeys)
                    .subtracting(systemMirroredKeys),
                "A new configurable preference must be considered by Restore Defaults")
        }

        // MARK: - Panel padding (#142)

        private var storedPanelPadding: Any? {
            suite.persistentDomain?[Preferences.Key.panelPadding.rawValue]
        }

        @Test func panelPaddingDefaultsToSixteenPoints() {
            #expect(preferences.panelPadding == 16)
            #expect(preferences.panelPadding == Preferences.Defaults.panelPadding)
            #expect(PointSetting.panelPadding.range.contains(Preferences.Defaults.panelPadding))
            #expect(Preferences.Key.panelPadding.rawValue == "panelPadding.v1")
            #expect(Preferences.configurableKeys.contains(.panelPadding))
        }

        @Test func panelPaddingRoundTrips() {
            preferences.panelPadding = 24

            #expect(storedPanelPadding as? Double == 24)
            #expect(Preferences(defaults: defaults).panelPadding == 24)
        }

        @Test func settingAPaddingOutsideTheBoundsStoresItClamped() {
            preferences.panelPadding = 3
            #expect(preferences.panelPadding == 8)
            #expect(storedPanelPadding as? Double == 8)
            preferences.panelPadding = 99
            #expect(preferences.panelPadding == 40)
            preferences.panelPadding = 20.4
            #expect(preferences.panelPadding == 20)
        }

        @Test(arguments: [(3.0, 8.0), (99.0, 40.0)])
        func aStoredPaddingOutsideTheBoundsLoadsClampedAndIsWrittenBack(
            stored: Double, loaded: Double
        ) {
            defaults.set(stored, forKey: Preferences.Key.panelPadding.rawValue)

            #expect(Preferences(defaults: defaults).panelPadding == loaded)
            #expect(storedPanelPadding as? Double == loaded)
        }

        @Test func aStoredPaddingThatIsNotANumberLoadsTheDefault() {
            defaults.set("wide", forKey: Preferences.Key.panelPadding.rawValue)
            #expect(Preferences(defaults: defaults).panelPadding == 16)
            defaults.set(Double.nan, forKey: Preferences.Key.panelPadding.rawValue)
            #expect(Preferences(defaults: defaults).panelPadding == 16)
            // a Boolean bridges to 1.0 through `as? Double` and loaded as 8 pt
            defaults.set(true, forKey: Preferences.Key.panelPadding.rawValue)
            #expect(Preferences(defaults: defaults).panelPadding == 16)
        }

        @Test func panelPaddingIsObservable() {
            #expect(
                changeCount(reading: { _ = preferences.panelPadding }, after: { preferences.panelPadding = 30 }) == 1)
        }

        @Test func restoreDefaultsResetsPanelPadding() {
            preferences.panelPadding = 40

            preferences.restoreDefaults()

            #expect(preferences.panelPadding == 16)
            #expect(Preferences(defaults: defaults).panelPadding == 16)
        }

        @Test func restoreDefaultsPublishesOneCoherentWindowFilterRefresh() {
            preferences.includeOtherSpaces = false
            preferences.includeOtherDisplays = false
            preferences.includeMinimizedWindows = true
            preferences.includeHiddenApplicationWindows = true
            preferences.includePictureInPictureWindows = true
            // queue: nil delivers synchronously on the posting thread, this test's own
            nonisolated(unsafe) var refreshCount = 0
            let observer = NotificationCenter.default.addObserver(
                forName: Preferences.windowFiltersDidChange,
                object: preferences,
                queue: nil
            ) { _ in refreshCount += 1 }
            defer { NotificationCenter.default.removeObserver(observer) }

            preferences.restoreDefaults()

            #expect(refreshCount == 1)
        }
    }
}

/// Counts Observation `onChange` calls. They arrive synchronously on the main
/// thread that assigns the property, so the unchecked conformance is safe here.
private final class ChangeCounter: @unchecked Sendable {
    private(set) var count = 0
    func increment() { count += 1 }
}

@MainActor
private func observeNextChange(_ changes: ChangeCounter, _ read: () -> Void) {
    withObservationTracking(read, onChange: { changes.increment() })
}

/// How many changes an observer of `read` sees when `write` runs.
@MainActor
private func changeCount(reading read: () -> Void, after write: () -> Void) -> Int {
    let changes = ChangeCounter()
    observeNextChange(changes, read)
    write()
    return changes.count
}

// Thumbnail size (#140), apart so the suite stays inside SwiftLint's type length.
extension SharedAppState.PreferencesTests {
    // MARK: - Thumbnail size (#140)

    private var storedThumbnailWidth: Any? {
        suite.persistentDomain?[Preferences.Key.thumbnailWidth.rawValue]
    }

    @Test func thumbnailWidthDefaultsToTodaysCanvas() {
        #expect(preferences.thumbnailWidth == 188)
        #expect(Preferences.Defaults.thumbnailWidth == 188)
        #expect(PointSetting.thumbnailWidth.range == 128...360)
        #expect(PointSetting.thumbnailWidth.step == 1)
        #expect(Preferences.Key.thumbnailWidth.rawValue == "thumbnailWidth.v1")
        #expect(Preferences.configurableKeys.contains(.thumbnailWidth))
        #expect(PreferencesKeyMigration.keysAddedAfterSchemaOne.contains(.thumbnailWidth))
    }

    @Test func thumbnailWidthRoundTrips() {
        preferences.thumbnailWidth = 300

        #expect(storedThumbnailWidth as? Double == 300)
        #expect(Preferences(defaults: defaults).thumbnailWidth == 300)
    }

    @Test func settingAThumbnailWidthOutsideTheBoundsStoresItClamped() {
        preferences.thumbnailWidth = 100
        #expect(preferences.thumbnailWidth == 128)
        #expect(storedThumbnailWidth as? Double == 128)
        preferences.thumbnailWidth = 500
        #expect(preferences.thumbnailWidth == 360)
        preferences.thumbnailWidth = 200.6
        #expect(preferences.thumbnailWidth == 201)
    }

    @Test(arguments: [(100.0, 128.0), (500.0, 360.0)])
    func aStoredThumbnailWidthOutsideTheBoundsLoadsClampedAndIsWrittenBack(
        stored: Double, loaded: Double
    ) {
        defaults.set(stored, forKey: Preferences.Key.thumbnailWidth.rawValue)

        #expect(Preferences(defaults: defaults).thumbnailWidth == loaded)
        #expect(storedThumbnailWidth as? Double == loaded)
    }

    @Test func aStoredThumbnailWidthThatIsNotANumberLoadsTheDefault() {
        defaults.set("large", forKey: Preferences.Key.thumbnailWidth.rawValue)
        #expect(Preferences(defaults: defaults).thumbnailWidth == 188)
        defaults.set(true, forKey: Preferences.Key.thumbnailWidth.rawValue)
        #expect(Preferences(defaults: defaults).thumbnailWidth == 188)
        defaults.set(Double.infinity, forKey: Preferences.Key.thumbnailWidth.rawValue)
        #expect(Preferences(defaults: defaults).thumbnailWidth == 188)
    }

    @Test func thumbnailWidthIsObservable() {
        #expect(
            changeCount(reading: { _ = preferences.thumbnailWidth }, after: { preferences.thumbnailWidth = 240 }) == 1)
    }

    @Test func restoreDefaultsResetsThumbnailWidth() {
        preferences.thumbnailWidth = 360

        preferences.restoreDefaults()

        #expect(preferences.thumbnailWidth == 188)
        #expect(Preferences(defaults: defaults).thumbnailWidth == 188)
    }
}

// Title truncation (#144), apart so the suite stays inside SwiftLint's type length.
extension SharedAppState.PreferencesTests {
    @Test func titleTruncationDefaultsToEnd() {
        #expect(preferences.titleTruncation == .end)
        #expect(Preferences.Defaults.titleTruncation == .end)
        #expect(Preferences.Key.titleTruncation.rawValue == "titleTruncation.v1")
        #expect(Preferences.configurableKeys.contains(.titleTruncation))
    }

    @Test func titleTruncationRoundTripsAsItsRawValue() {
        preferences.titleTruncation = .start

        #expect(suite.persistentDomain?[Preferences.Key.titleTruncation.rawValue] as? String == "start")
        #expect(Preferences(defaults: defaults).titleTruncation == .start)
    }

    @Test func anInvalidStoredTitleTruncationLoadsEnd() {
        defaults.set("bogus", forKey: Preferences.Key.titleTruncation.rawValue)

        #expect(Preferences(defaults: defaults).titleTruncation == .end)
    }

    @Test func titleTruncationIsObservable() {
        #expect(
            changeCount(reading: { _ = preferences.titleTruncation }, after: { preferences.titleTruncation = .middle })
                == 1
        )
    }

    @Test func restoreDefaultsResetsTitleTruncation() {
        preferences.titleTruncation = .middle

        preferences.restoreDefaults()

        #expect(preferences.titleTruncation == .end)
        #expect(Preferences(defaults: defaults).titleTruncation == .end)
    }
}

// Preview scaling (#146), apart so the suite stays inside SwiftLint's type length.
extension SharedAppState.PreferencesTests {
    @Test func previewScalingDefaultsToFill() {
        #expect(preferences.previewScaling == .fill)
        #expect(Preferences.Defaults.previewScaling == .fill)
        #expect(Preferences.Key.previewScaling.rawValue == "previewScaling.v1")
        #expect(Preferences.configurableKeys.contains(.previewScaling))
        #expect(PreferencesKeyMigration.keysAddedAfterSchemaOne.contains(.previewScaling))
    }

    @Test func previewScalingRoundTripsAsItsRawValue() {
        preferences.previewScaling = .fit

        #expect(suite.persistentDomain?[Preferences.Key.previewScaling.rawValue] as? String == "fit")
        #expect(Preferences(defaults: defaults).previewScaling == .fit)
    }

    @Test func anInvalidStoredPreviewScalingLoadsFill() {
        defaults.set("stretch", forKey: Preferences.Key.previewScaling.rawValue)

        #expect(Preferences(defaults: defaults).previewScaling == .fill)
    }

    @Test func previewScalingIsObservable() {
        #expect(
            changeCount(reading: { _ = preferences.previewScaling }, after: { preferences.previewScaling = .fit })
                == 1
        )
    }

    @Test func restoreDefaultsResetsPreviewScaling() {
        preferences.previewScaling = .fit

        preferences.restoreDefaults()

        #expect(preferences.previewScaling == .fill)
        #expect(Preferences(defaults: defaults).previewScaling == .fill)
    }
}

// The app badge (#141), apart so the suite stays inside SwiftLint's type length.
extension SharedAppState.PreferencesTests {
    @Test func theBadgeDefaultsToBottomRightAt48() {
        #expect(preferences.previewBadgeStyle == PreviewBadgeStyle(placement: .bottomRight, size: 48))
        for key in [Preferences.Key.previewBadgePlacement, .previewBadgeSize] {
            #expect(Preferences.configurableKeys.contains(key))
            #expect(PreferencesKeyMigration.keysAddedAfterSchemaOne.contains(key))
        }
        #expect(Preferences.Key.previewBadgePlacement.rawValue == "previewBadgePlacement.v1")
        #expect(Preferences.Key.previewBadgeSize.rawValue == "previewBadgeSize.v1")
    }

    @Test func theBadgeSettingsRoundTrip() {
        preferences.previewBadgePlacement = .center
        preferences.previewBadgeSize = 60

        #expect(suite.persistentDomain?[Preferences.Key.previewBadgePlacement.rawValue] as? String == "center")
        #expect(Preferences(defaults: defaults).previewBadgeStyle == PreviewBadgeStyle(placement: .center, size: 60))
    }

    @Test func invalidStoredBadgeSettingsLoadRepaired() {
        defaults.set("topLeft", forKey: Preferences.Key.previewBadgePlacement.rawValue)
        defaults.set(90.0, forKey: Preferences.Key.previewBadgeSize.rawValue)

        let loaded = Preferences(defaults: defaults)
        #expect(loaded.previewBadgePlacement == .bottomRight)
        #expect(loaded.previewBadgeSize == 64)
        preferences.previewBadgeSize = 10
        #expect(preferences.previewBadgeSize == 32)
    }

    @Test func restoreDefaultsResetsTheBadge() {
        preferences.previewBadgePlacement = .center
        preferences.previewBadgeSize = 33

        preferences.restoreDefaults()

        #expect(preferences.previewBadgeStyle == PreviewBadgeStyle())
        #expect(Preferences(defaults: defaults).previewBadgeStyle == PreviewBadgeStyle())
    }
}

// Icon size (#145), apart so the suite stays inside SwiftLint's type length.
extension SharedAppState.PreferencesTests {
    @Test func iconSizeDefaultsToTodaysLargeIcon() {
        #expect(preferences.iconSize == 88)
        #expect(PointSetting.iconSize.range == 48...128)
        #expect(PointSetting.iconSize.step == 1)
        #expect(Preferences.Key.iconSize.rawValue == "iconSize.v1")
        #expect(Preferences.configurableKeys.contains(.iconSize))
        #expect(PreferencesKeyMigration.keysAddedAfterSchemaOne.contains(.iconSize))
    }

    @Test func iconSizeClampsWhenSetAndWhenLoaded() {
        preferences.iconSize = 10
        #expect(preferences.iconSize == 48)
        preferences.iconSize = 87.6
        #expect(Preferences(defaults: defaults).iconSize == 88)
        defaults.set(200.0, forKey: Preferences.Key.iconSize.rawValue)
        #expect(Preferences(defaults: defaults).iconSize == 128)
        #expect(suite.persistentDomain?[Preferences.Key.iconSize.rawValue] as? Double == 128)
        defaults.set("large", forKey: Preferences.Key.iconSize.rawValue)
        #expect(Preferences(defaults: defaults).iconSize == 88)
    }

    @Test func iconSizeIsObservableAndRestored() {
        #expect(changeCount(reading: { _ = preferences.iconSize }, after: { preferences.iconSize = 60 }) == 1)
        preferences.restoreDefaults()
        #expect(preferences.iconSize == 88)
        #expect(Preferences(defaults: defaults).iconSize == 88)
    }
}
