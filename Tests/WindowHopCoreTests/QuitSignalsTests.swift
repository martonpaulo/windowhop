import Foundation
import Synchronization
import Testing

@testable import WindowHopCore

/// A signal that asks the app to quit is handled on a queue, also when the process
/// started with it blocked. `SIGUSR2` stands in: nothing else here uses it, and a
/// failure cannot end the test run by the signal the app listens to.
struct QuitSignalsTests {
    @Test(.timeLimit(.minutes(1)))
    func aBlockedSignalReachesTheQueue() async {
        let label = "windowhop-tests.signals"
        let queue = DispatchQueue(label: label)
        let onQueue: Bool = await withCheckedContinuation { done in
            let pending = Mutex<CheckedContinuation<Bool, Never>?>(done)
            DispatchQueue.main.async {
                var mask = sigset_t()
                sigemptyset(&mask)
                sigaddset(&mask, SIGUSR2)
                pthread_sigmask(SIG_BLOCK, &mask, nil)
                Self.signals = QuitSignals([SIGUSR2], queue: queue) {
                    let isOnQueue = String(cString: __dispatch_queue_get_label(nil)) == label
                    pending.withLock { waiting in
                        waiting?.resume(returning: isOnQueue)
                        waiting = nil
                    }
                }
                kill(getpid(), SIGUSR2)
            }
        }
        #expect(onQueue)
        await MainActor.run { Self.signals = nil }
    }

    @MainActor private static var signals: QuitSignals?
}
