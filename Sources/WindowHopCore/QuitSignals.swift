import Foundation

/// Turns the signals that ask a process to end into an ordinary quit: Activity
/// Monitor and a logout send `SIGTERM`, a terminal `SIGINT` and `SIGHUP`. Their
/// default action ends the process at once, in the middle of a capture.
///
/// The work runs on a queue and never in a signal handler, where a lock the
/// interrupted thread holds would stop it (AltTab c3304dde). The signals are also
/// unblocked: a process inherits the blocked ones of whatever started it.
final class QuitSignals {
    private let sources: [any DispatchSourceSignal]

    /// `onSignal` runs on `queue`, which must not be main: main can be waiting for
    /// an app that does not answer.
    init(
        _ signals: [Int32] = [SIGTERM, SIGINT, SIGHUP], queue: DispatchQueue, onSignal: @escaping @Sendable () -> Void
    ) {
        var mask = sigset_t()
        sigemptyset(&mask)
        sources = signals.map { number in
            signal(number, SIG_IGN)
            sigaddset(&mask, number)
            let source = DispatchSource.makeSignalSource(signal: number, queue: queue)
            source.setEventHandler(handler: onSignal)
            source.resume()
            return source
        }
        pthread_sigmask(SIG_UNBLOCK, &mask, nil)
    }
}
