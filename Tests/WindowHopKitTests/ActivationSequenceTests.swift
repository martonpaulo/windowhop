import Foundation
import Testing

@testable import WindowHopKit

/// The app comes forward without waiting for its Accessibility answers (#196).
struct ActivationSequenceTests {
    /// A target app stopped by SIGSTOP never answers: its Accessibility step
    /// stays blocked, and the activation request has still been made, within a
    /// fixed time.
    @Test func activationIsRequestedWhileTheAccessibilityStepIsStuck() {
        let release = DispatchSemaphore(value: 0)
        let finished = DispatchSemaphore(value: 0)
        let queue = DispatchQueue(label: "test.ax-actions")
        let events = Recorder()
        let start = Date()

        ActivationSequence.run(
            requestActivation: { events.record("activate") },
            enqueue: { queue.async(execute: $0) },
            accessibilitySteps: {
                events.record("ax-start")
                release.wait()  // the busy app: no answer yet
                events.record("ax-done")
                finished.signal()
            })

        let elapsed = Date().timeIntervalSince(start)
        let seen = events.all
        #expect(seen.first == "activate")
        #expect(!seen.contains("ax-done"))
        #expect(elapsed < 0.15, "the switch waited for the busy app")
        release.signal()
        finished.wait()
    }
}

private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [String] = []

    func record(_ event: String) {
        lock.lock()
        events.append(event)
        lock.unlock()
    }

    var all: [String] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }
}
