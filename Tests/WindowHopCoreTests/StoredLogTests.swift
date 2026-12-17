import Foundation
import OSLog
import Testing
import WindowHopSupport
import WindowHopTestSupport

@testable import WindowHopAccessibility

/// This process's stored messages, read back from the system log. `body`'s own are the
/// ones after those already there: an entry's date can be earlier than a `Date()` taken
/// before it, so dates cannot separate them.
@MainActor
enum StoredLog {
    static func notices(during body: () async throws -> Void) async throws -> [String] {
        let before = try all().count
        try await body()
        return try Array(all().dropFirst(before))
    }

    private static func all() throws -> [String] {
        try OSLogStore(scope: .currentProcessIdentifier)
            .getEntries(matching: NSPredicate(format: "subsystem == %@", Log.subsystem))
            .compactMap { $0 as? OSLogEntryLog }
            .filter { $0.level == .notice }
            .map(\.composedMessage)
    }
}

extension SharedAppState {
    /// WindowHop's rare failures reach a level macOS keeps (#200).
    @MainActor
    struct StoredLogTests {
        @Test func everyStoredEventIsANoticeWithNumbersOnly() async throws {
            let expected: [(Log.StoredEvent, String)] = [
                (.observerGaveUp(pid: 901), "observer pid=901 gave up"),
                (.observerRecovered(pid: 902), "observer pid=902 recovered"),
                (.activationFallback(pid: 903), "activation fall-back ran for pid=903"),
                (.eventTapTurnedOnAgain(.timeout), "event tap turned on again, it was disabled: timeout"),
                (.eventTapTurnedOnAgain(.userInput), "event tap turned on again, it was disabled: user input"),
                (.eventTapTurnedOnAgain(.foundOff), "event tap turned on again, it was disabled: found off"),
                (.sessionUnavailable(trackedWindows: 904), "session unavailable, 904 window(s) tracked"),
                (.sessionUsable(removedWindows: 905), "session usable again, 905 window(s) removed meanwhile"),
                (.recoveryRemoved(windows: 906, pid: 907), "session recovery removed 906 window(s) of pid=907"),
            ]
            let stored = try await StoredLog.notices { for (event, _) in expected { Log.store(event) } }
            for (event, message) in expected {
                #expect(stored.contains(message), "\(event)")
            }
        }

        /// A lock followed by a sleep is one period: one message when it starts and one
        /// when it ends, and none while the session stays usable.
        @Test func anUnavailableSessionIsStoredOnceAtEachEnd() async throws {
            let isolated = try IsolatedPreferences()
            defer { isolated.remove() }
            let store = WindowStore(
                preferences: isolated.preferences,
                evictPreview: { _ in })
            let stored = try await StoredLog.notices {
                for isUsable in [true, false, false, true, true] { store.storeSessionChange(isUsable: isUsable) }
            }
            #expect(
                stored.filter { $0.hasPrefix("session ") } == [
                    "session unavailable, 0 window(s) tracked",
                    "session usable again, 0 window(s) removed meanwhile",
                ])
        }
    }
}
