import Foundation
import Testing
import WindowHopTestSupport

@testable import WindowHopKit

extension SharedAppState {
    /// The Launch at login default after an upgrade. It needs an empty registration
    /// domain, as a first launch finds it, and Foundation on Linux ignores
    /// `setVolatileDomain(_:forName:)`, so these Kit tests run on the Mac.
    @MainActor
    final class LaunchAtLoginUpgradeTests {
        private var unregisteredSuites: [TestDefaults] = []

        isolated deinit {
            for suite in unregisteredSuites { suite.remove() }
        }

        @Test func upgradedInstallKeepsOldLaunchAtLoginDefault() throws {
            let (upgradedDefaults, suite) = try unregisteredDefaults()
            upgradedDefaults.set(true, forKey: Preferences.Key.firstLaunchCompleted.rawValue)

            let upgraded = Preferences(defaults: upgradedDefaults)

            #expect(upgraded.launchAtLogin, "the installation accepted the old On default")
            #expect((stored(.launchAtLogin, in: suite) as? Bool) == true)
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
    }
}
