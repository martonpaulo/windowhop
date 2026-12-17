import AppKit
import Synchronization
import Testing
import WindowHopCapture
import WindowHopCore
import WindowHopKit
import WindowHopSupport
import WindowHopTestSupport

@testable import WindowHopAccessibility
@testable import WindowHopUI

extension SharedAppState {
    /// Settings › Diagnostics over real `TrackedApp` observers of Finder (#157):
    /// observer states, the counts against the snapshot's, the title-free report
    /// and the change handler. Subscribing only listens; it changes nothing.
    @MainActor
    struct DiagnosticsTests {
        private static func finder() throws -> NSRunningApplication {
            guard
                let process = NSRunningApplication.runningApplications(
                    withBundleIdentifier: "com.apple.finder"
                ).first
            else {
                try Test.cancel("needs a logged-in session with Finder running")
            }
            return process
        }

        /// The observer's status behind the work already queued on the reads queue.
        private func status(of app: TrackedApp) async -> ObserverStatus? {
            await app.observer.status(isProhibited: false)
        }

        /// Lets the main-queue hops the observer scheduled run.
        private func drainMain() async {
            await withCheckedContinuation { done in
                BackgroundWork.axReadsQueue.async { DispatchQueue.main.async { done.resume() } }
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func anUnresponsiveAppGivesUpThenIsObservedAfterARevive() async throws {
            let isolated = try IsolatedPreviews()
            defer { isolated.remove() }
            let store = WindowStore(
                preferences: isolated.preferences,
                evictPreview: { [previews = isolated.previews] in previews.evict($0) })
            let changes = Locked(0)
            store.onDiagnosticsChange = { changes.update { $0 += 1 } }
            let responsive = Locked(false)
            let retries = HeldDiagnosticsRetries()
            let app = TrackedApp(
                try Self.finder(), router: store.router, retryScheduler: retries.schedule,
                firstSubscriber: { _, _, _, _ in
                    guard responsive.value else { throw WindowHopAccessibility.AXError.runtimeError }
                    return true
                })
            defer { app.stopObserving() }
            // every launch attempt fails, so the observer runs out of retries
            _ = await status(of: app)
            while retries.runAll(on: BackgroundWork.axReadsQueue) > 0 {
                _ = await status(of: app)
            }
            #expect(await status(of: app) == .gaveUp)
            await drainMain()
            let changesAfterGivingUp = changes.value
            #expect(changesAfterGivingUp > 0, "the open pane was not told the observer gave up")
            // the app recovers; Rescan's revive finds it
            responsive.update { $0 = true }
            app.reviveIfEligible()
            #expect(await status(of: app) == .observing)
            await drainMain()
            let changesWhileOpen = changes.value
            #expect(changesWhileOpen > changesAfterGivingUp)
            // with the pane closed, a phase change reaches no handler
            store.onDiagnosticsChange = nil
            app.stopObserving()
            _ = await status(of: app)
            await drainMain()
            #expect(changes.value == changesWhileOpen)
        }

        /// macOS keeps one message for the failure and one for the recovery, none for a
        /// revive that fails again (#200).
        @Test(.timeLimit(.minutes(1)))
        func givingUpAndRecoveringAreStoredOnceEach() async throws {
            let isolated = try IsolatedPreviews()
            defer { isolated.remove() }
            let store = WindowStore(
                preferences: isolated.preferences,
                evictPreview: { [previews = isolated.previews] in previews.evict($0) })
            let responsive = Locked(false)
            let retries = HeldDiagnosticsRetries()
            let app = TrackedApp(
                try Self.finder(), router: store.router, retryScheduler: retries.schedule,
                firstSubscriber: { _, _, _, _ in
                    guard responsive.value else { throw WindowHopAccessibility.AXError.runtimeError }
                    return true
                })
            defer { app.stopObserving() }
            let stored = try await StoredLog.notices {
                _ = await status(of: app)
                while retries.runAll(on: BackgroundWork.axReadsQueue) > 0 {
                    _ = await status(of: app)
                }
                app.reviveIfEligible()
                #expect(await status(of: app) == .gaveUp)
                responsive.update { $0 = true }
                app.reviveIfEligible()
                #expect(await status(of: app) == .observing)
            }
            let observer = "observer pid=\(app.pid) "
            #expect(stored.filter { $0.hasPrefix(observer) } == [observer + "gave up", observer + "recovered"])
        }

        @Test func countsMatchTheSnapshotsAndTheReportHoldsNoTitle() throws {
            let isolated = try IsolatedPreviews()
            defer { isolated.remove() }
            let store = WindowStore(
                preferences: isolated.preferences,
                evictPreview: { [previews = isolated.previews] in previews.evict($0) })
            let retries = HeldDiagnosticsRetries()
            let app = TrackedApp(
                try Self.finder(), router: store.router, retryScheduler: retries.schedule,
                firstSubscriber: { _, _, _, _ in true })
            defer { app.stopObserving() }
            let titles = ["Quarterly plan.pages", "Finder", "https://example.com/private"]
            func window(_ title: String, minimized: Bool = false, actual: Bool = true) -> TrackedWindow {
                var attributes = AXAttributes()
                attributes.title = title
                attributes.document = "/Users/someone/Documents/\(title)"
                attributes.role = "AXWindow"
                attributes.subrole = actual ? "AXStandardWindow" : "AXUnknown"
                attributes.isMinimized = minimized
                attributes.size = CGSize(width: 800, height: 600)
                return TrackedWindow(
                    ax: AXUIElementCreateApplication(app.pid), app: app, attributes: attributes,
                    tabs: .standalone)
            }
            let windows = [
                window(titles[0]), window(titles[1], minimized: true), window(titles[2], actual: false),
            ]
            let policy = isolated.preferences.windowInclusionPolicy
            let classify = { WindowStore.outcome(of: $0, policy: policy, activeScreen: nil) }
            var snapshotCounts = WindowCounts()
            for window in windows { snapshotCounts.add(classify(window)) }
            let rows = WindowStore.diagnostics(
                apps: [app], windows: windows, statuses: [app.pid: .observing], classify: classify)
            #expect(rows.count == 1)
            #expect(rows.first?.windows == snapshotCounts)
            #expect(rows.first?.windows.notActual == 1)
            #expect(rows.first?.windows.excluded[.minimized] == 1)
            let report = DiagnosticsReport.text(
                apps: rows, appVersion: AppVersion(infoDictionary: [:]), macOSVersion: "Version 26.1")
            #expect(report.contains("Finder (com.apple.finder): Observing"))
            for title in titles where title != "Finder" {
                #expect(!report.contains(title), "the report holds a window title")
            }
            // the app is named once; a window titled like it adds nothing
            #expect(report.components(separatedBy: "Finder").count - 1 == 1)
            #expect(!report.contains("/Users/someone"))
        }

        @Test func thePaneListensOnlyWhileOpen() async {
            let installed = Locked(false)
            let source = DiagnosticsSource(
                load: { [] }, rescan: {},
                observe: { change in installed.update { $0 = change != nil } })
            let model = DiagnosticsModel(source: source)
            #expect(!installed.value)
            model.appear()
            #expect(installed.value)
            model.disappear()
            #expect(!installed.value)
            model.appear()
            model.appear()
            model.disappear()
            #expect(!installed.value)
        }

        @Test func aBurstOfChangesReloadsOnce() async {
            let loads = Locked(0)
            let model = DiagnosticsModel(
                source: DiagnosticsSource(
                    load: {
                        loads.update { $0 += 1 }
                        return []
                    }, rescan: {}, observe: { _ in }))
            for _ in 0..<5 { model.queueReload() }
            await drainMain()
            await drainMain()
            #expect(loads.value == 1)
            #expect(model.loaded)
        }

        @Test func copyReportWritesThePlainTextReport() {
            let pasteboard = NSPasteboard.withUniqueName()
            defer { pasteboard.releaseGlobally() }
            let model = DiagnosticsModel(source: .fixed([]))
            model.copyReport(to: pasteboard)
            #expect(pasteboard.string(forType: .string)?.hasPrefix("WindowHop diagnostics\n") == true)
            #expect(model.reportCopied)
        }
    }
}

/// Holds the observers' retries instead of waiting out their delays (#172).
private final class HeldDiagnosticsRetries: Sendable {
    private let work = Mutex<[@Sendable () -> Void]>([])

    var schedule: AppObserver.RetryScheduler {
        { [self] _, retry in work.withLock { $0.append(retry) } }
    }

    func runAll(on queue: DispatchQueue) -> Int {
        let due = work.withLock { held in
            defer { held.removeAll() }
            return held
        }
        for retry in due { queue.async(execute: retry) }
        return due.count
    }
}

/// A value shared with the closures a test hands to the engine.
private final class Locked<Value: Sendable>: Sendable {
    private let storage: Mutex<Value>

    init(_ value: Value) {
        storage = Mutex(value)
    }

    var value: Value { storage.withLock { $0 } }

    func update(_ change: (inout Value) -> Void) {
        storage.withLock { change(&$0) }
    }
}
