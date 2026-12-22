import AppKit

/// Dedicated threads and queues, trimmed from AltTab's BackgroundWork.
/// AX observers and the event tap each get a thread with a live CFRunLoop so their
/// callbacks never contend with the main thread; AX reads/writes go through serial
/// queues so a beach-balling app can never stall the UI or the input callback.
public enum BackgroundWork {
    /// Hosts every AXObserver's run-loop source.
    public static let axEventsThread = RunLoopThread(name: "windowhop.ax-events")
    /// Hosts the CGEvent tap's run-loop source.
    public static let eventTapThread = RunLoopThread(name: "windowhop.event-tap")
    /// All AX attribute reads and discovery work. A serial queue that is also the
    /// executor of every `AppObserver` actor, so observer state is actor-isolated
    /// while keeping FIFO order with the other AX reads.
    public static let axReadsQueue = DispatchSerialQueue(label: "windowhop.ax-reads", qos: .userInteractive)
    /// AX actions (raise, close, de-fullscreen) so they can't block reads or the UI.
    public static let axActionsQueue = DispatchQueue(label: "windowhop.ax-actions", qos: .userInteractive)
    /// App icons, which macOS's icon service gives: it can take seconds, or not answer at
    /// all, on a Mac that is busy (#212). Serial, so a service that hangs holds one thread.
    public static let iconsQueue = DispatchQueue(label: "windowhop.icons", qos: .userInitiated)

    public static func start() {
        _ = axEventsThread.runLoop
        _ = eventTapThread.runLoop
    }
}

/// A thread that runs a CFRunLoop forever, so CFMachPort/AXObserver sources can live off-main.
///
/// `@unchecked Sendable` invariant: `_runLoop` is written exactly once, on the new
/// thread, before `readySemaphore` signals; `init` waits for that signal, so every
/// read (which can only happen after `init` returns) sees the final value. CFRunLoop
/// itself is thread-safe for adding and removing sources from other threads.
public final class RunLoopThread: @unchecked Sendable {
    private let readySemaphore = DispatchSemaphore(value: 0)
    private var _runLoop: CFRunLoop!

    public var runLoop: CFRunLoop { _runLoop }

    init(name: String) {
        let thread = Thread { [weak self] in
            self?._runLoop = CFRunLoopGetCurrent()
            self?.readySemaphore.signal()
            // keep the run loop alive with a port source; CFRunLoopRun exits without sources
            var context = CFRunLoopSourceContext()
            let source = CFRunLoopSourceCreate(nil, 0, &context)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .defaultMode)
            CFRunLoopRun()
        }
        thread.name = name
        thread.qualityOfService = .userInteractive
        thread.start()
        readySemaphore.wait()
    }
}
