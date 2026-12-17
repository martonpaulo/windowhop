import Foundation
import WindowHopKit

/// A `Preferences` over its own throwaway `UserDefaults` suite, so a test never
/// reads or changes the developer's real settings. Call `remove()` in the suite's deinit.
@MainActor
open class IsolatedPreferences {
    private let suite: TestDefaults
    public var defaults: UserDefaults { suite.defaults }
    public let preferences: Preferences

    public init() throws {
        suite = try TestDefaults()
        preferences = Preferences(defaults: suite.defaults)
    }

    public func remove() {
        suite.remove()
    }
}
