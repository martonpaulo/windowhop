import AppKit
import Synchronization
import Testing
import WindowHopKit
import WindowHopSupport
import WindowHopTestSupport

@testable import WindowHopAccessibility

extension SharedAppState {
    /// Drives real `TrackedApp` observers (against Finder) through overlapping
    /// start/stop requests. Run with `swift test --sanitize=thread` to check that observer
    /// state stays confined to the AX reads queue; without the sanitizer it still checks
    /// that no pending work revives a stopped app.
    @MainActor
    struct TrackedAppLifecycleTests {
        /// Reads each app's phase inside its observer actor, behind the work already queued.
        /// The test suspends while it waits, so the main actor keeps serving the main-queue
        /// hops the observers schedule (XCTest's `wait(for:timeout:)` spun the run loop).
        private func phases(of apps: [TrackedApp]) async -> [ObserverLifecycle.Phase] {
            let observers = apps.map(\.observer)
            return await withCheckedContinuation { read in
                BackgroundWork.axReadsQueue.async {
                    let phases = observers.map { observer in
                        observer.assumeIsolated { $0.lifecycle.phase }
                    }
                    read.resume(returning: phases)
                }
            }
        }

        /// The xctest runner is not a registered app (NSRunningApplication.current has pid
        /// -1), so observe Finder: subscribing only listens, it changes nothing.
        private func finder() throws -> NSRunningApplication {
            guard
                let process = NSRunningApplication.runningApplications(
                    withBundleIdentifier: "com.apple.finder"
                ).first
            else {
                try Test.cancel("needs a logged-in session with Finder running")
            }
            return process
        }

        @Test(.timeLimit(.minutes(2)))
        func stopInvalidatesPendingObserverWorkUnderStress() async throws {
            let process = try finder()
            // a store that never starts: the discovery each first subscription requests
            // reaches it and is dropped, as it is for an app the store no longer tracks
            let isolated = try IsolatedPreferences()
            defer { isolated.remove() }
            let store = WindowStore(
                preferences: isolated.preferences,
                evictPreview: { _ in })
            let retries = HeldRetries()
            let apps = (0..<40).map { _ in
                TrackedApp(process, router: store.router, retryScheduler: retries.schedule)
            }
            for (index, app) in apps.enumerated() {
                app.startObserving()
                app.startObserving()
                if index.isMultiple(of: 2) {
                    app.stopObserving()
                    app.startObserving()
                }
            }
            // let first attempts land, and possibly schedule retries, before stopping the rest
            _ = await phases(of: apps)
            for app in apps { app.stopObserving() }
            for app in apps { app.startObserving() }
            // run every retry the observers scheduled, now, instead of outliving their
            // delays (#172): each must find its generation stale and schedule no other
            for _ in 0..<AppObserverRetryRounds.max {
                guard retries.runAll(on: BackgroundWork.axReadsQueue) > 0 else { break }
                _ = await phases(of: apps)
            }
            #expect(retries.pending == 0, "a stale retry scheduled another")
            #expect(await phases(of: apps) == Array(repeating: .stopped, count: apps.count))
        }

        /// macOS's icon service once gave no answer for more than 30 seconds, on GitHub's Intel
        /// runner: the switcher waited for it on main and never opened (#212).
        @Test(.timeLimit(.minutes(1)))
        func anIconThatMacOSIsSlowToGiveHoldsNothing() async throws {
            let isolated = try IsolatedPreferences()
            defer { isolated.remove() }
            let store = WindowStore(preferences: isolated.preferences, evictPreview: { _ in })
            let process = try finder()
            let answer = DispatchSemaphore(value: 0)
            let picture = NSImage(size: NSSize(width: 1, height: 1))
            var tracked: TrackedApp?
            await withCheckedContinuation { read in
                let app = TrackedApp(
                    process, router: store.router, iconsQueue: DispatchQueue(label: "slow icons"),
                    readIcon: { _ in
                        answer.wait()
                        return picture
                    }, onIconRead: { read.resume() })
                #expect(app.icon == nil, "the reader still waits, and main does not")
                tracked = app
                answer.signal()
            }
            #expect(tracked?.icon === picture)
            tracked?.stopObserving()
        }
    }
}

/// Holds the observers' retries instead of waiting out their delays (#172).
private final class HeldRetries: Sendable {
    private let work = Mutex<[@Sendable () -> Void]>([])

    var pending: Int { work.withLock { $0.count } }

    /// The `AppObserver.RetryScheduler` the test injects: it ignores the delay.
    var schedule: AppObserver.RetryScheduler {
        { [self] _, retry in work.withLock { $0.append(retry) } }
    }

    /// Queues every held retry on `queue`, where retries run; returns how many.
    func runAll(on queue: DispatchQueue) -> Int {
        let due = work.withLock { held in
            defer { held.removeAll() }
            return held
        }
        for retry in due { queue.async(execute: retry) }
        return due.count
    }
}

/// A bound on retry rounds; a stale generation schedules none, so one round suffices.
private enum AppObserverRetryRounds {
    static let max = 3
}
