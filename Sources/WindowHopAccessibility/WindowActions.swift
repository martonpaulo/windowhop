import AppKit
import ApplicationServices
import Synchronization
import WindowHopKit
import WindowHopSupport

/// Window actions over public AX APIs only. AltTab uses private SkyLight calls
/// (_SLPSSetFrontProcessWithOptions) here; the public equivalent is to make the
/// window main, raise it, and activate its app. The settable
/// kAXFrontmostAttribute, honored regardless of cooperative-activation rules
/// because the caller holds Accessibility permission, is only a fall-back: it
/// fronts every window of the app on every display (#41).
@MainActor
public enum WindowActions {
    /// Schedules main-thread UI only after every previously requested AX action
    /// has finished. This prevents a committed activation already in flight from
    /// stealing focus back from Settings or a confirmation dialog.
    public static func afterPendingActions(_ action: @escaping @MainActor @Sendable () -> Void) {
        BackgroundWork.axActionsQueue.async {
            DispatchQueue.main.async(execute: action)
        }
    }

    /// Increases with every activation, WindowHop's own window included, so
    /// only the newest one's fall-back runs; see activate (#174).
    static var activationGeneration: Int { generations.withLock { $0 } }

    /// Behind a lock because the actions queue asks, before it touches a window,
    /// whether its switch is still the newest.
    private nonisolated static let generations = Mutex(0)

    /// Brings WindowHop's own window forward, then calls `completion` on the
    /// main thread. A seam for tests, which must never show or key a window
    /// nor make the test process frontmost.
    static var presentOwnWindow: @MainActor (NSWindow, (@MainActor @Sendable () -> Void)?) -> Void = {
        native, completion in
        // cooperative NSApp.activate() is sometimes DENIED (macOS 14+ never
        // saw "real" user input reach WindowHop — the tap consumed it),
        // leaving the window ordered but behind. The AX frontmost attribute
        // on our own process is permission-backed and always works — the
        // same mechanism used for every other app.
        NSApp.activate()
        native.makeKeyAndOrderFront(nil)
        native.orderFrontRegardless()
        BackgroundWork.axActionsQueue.async {
            let ownElement = AXUIElementCreateApplication(ProcessInfo.processInfo.processIdentifier)
            try? ownElement.setAttribute(kAXFrontmostAttribute, true)
            DispatchQueue.main.async { completion?() }
        }
    }

    /// Brings `window` forward and, for an entry of the tabs list, selects
    /// `tab` in it (#192).
    public static func activate(
        _ window: TrackedWindow,
        tab: AXUIElement? = nil,
        completion: (@MainActor @Sendable () -> Void)? = nil
    ) {
        // Every activation makes the earlier ones' pending fall-backs stale,
        // the own window's too: otherwise a switch to another app followed
        // within the fall-back delay by one to Settings pulls that app back
        // in front of Settings (#174).
        let generation = generations.withLock { count in
            count &+= 1
            return count
        }
        if let native = window.nativeWindow {
            // own Settings window (see presentOwnWindow)
            presentOwnWindow(native, completion)
            return
        }
        guard let ax = window.ax, let app = window.app else {
            completion?()
            return
        }
        // Raise the one window, activate its app, then raise the window again: the
        // first raise alone can leave a window on another Space behind (#199).
        // kAXFrontmostAttribute on the application brings forward every window of
        // the app on every display, so a same-app window on another display jumped
        // in front too (#41, measured with a two-display probe). activate() raises only the main and key windows. It is
        // cooperative and can be refused, so the AX attribute stays as a fall-back
        // when the app in front before the switch still is after a short wait.
        // Only the newest switch acts, at every stage: after two quick switches, a
        // slow first one would otherwise pull focus back to its app.
        let previous = FocusedApplication()
        let steps = ActivationStep.steps(isMinimized: window.isMinimized, selectsTab: tab != nil)
        let stepsAfter = ActivationStep.stepsAfterActivation(selectsTab: tab != nil)
        let sequence = ActivationSequence(
            isNewest: { generation == activationGeneration },
            activate: {
                app.runningApplication.activate()
                fallBackIfRefused(app, generation: generation, previous: previous, completion: completion)
            },
            afterActivation: {
                BackgroundWork.axActionsQueue.async {
                    if generations.withLock({ $0 }) == generation {
                        for step in stepsAfter { perform(step, on: ax, tab: tab) }
                    }
                }
            },
            superseded: { completion?() })
        BackgroundWork.axActionsQueue.async {
            // read before anything changes, to tell a refused switch from a third
            // app that the person brought forward meanwhile (#197)
            previous.read()
            if generations.withLock({ $0 }) == generation {
                for step in steps { perform(step, on: ax, tab: tab) }
            }
            DispatchQueue.main.async { sequence.stepsFinished() }
        }
    }

    private nonisolated static func perform(_ step: ActivationStep, on window: AXUIElement, tab: AXUIElement?) {
        switch step {
        case .restore: try? window.setAttribute(kAXMinimizedAttribute, false)
        case .makeMain: try? window.setAttribute(kAXMainAttribute, true)
        case .raise: try? window.performAction(kAXRaiseAction)
        case .selectTab:
            // a tab that is already selected is left alone, and a closed one
            // answers with an error
            if let tab, (try? tab.attributes([kAXValueAttribute]))?.number != 1 {
                try? tab.performAction(kAXPressAction)
            }
        }
    }

    private static func fallBackIfRefused(
        _ app: TrackedApp, generation: Int, previous: FocusedApplication,
        completion: (@MainActor @Sendable () -> Void)?
    ) {
        let pid = app.runningApplication.processIdentifier
        DispatchQueue.main.asyncAfter(deadline: .now() + ActivationFallback.delay) {
            guard generation == activationGeneration else {
                completion?()
                return
            }
            BackgroundWork.axActionsQueue.async {
                if generations.withLock({ $0 }) == generation,
                    ActivationFallback.isNeeded(
                        focusedPID: focusedApplicationPID(), previousPID: previous.pid, targetPID: pid)
                {
                    try? app.axElement.setAttribute(kAXFrontmostAttribute, true)
                    Log.store(.activationFallback(pid: pid))
                }
                DispatchQueue.main.async { completion?() }
            }
        }
    }

    /// The app in front before a switch: read and used on the actions queue, in
    /// that order.
    private final class FocusedApplication: Sendable {
        private let value = Mutex<pid_t?>(nil)
        nonisolated var pid: pid_t? { value.withLock { $0 } }
        nonisolated func read() {
            let pid = focusedApplicationPID()
            value.withLock { $0 = pid }
        }
    }

    /// The process macOS reports as focused right now, read through the
    /// system-wide AX element (NSWorkspace's cached value lags behind).
    nonisolated private static func focusedApplicationPID() -> pid_t? {
        var value: AnyObject?
        let result = AXUIElementCopyAttributeValue(
            AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute as CFString, &value)
        guard result == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        var pid: pid_t = 0
        guard AXUIElementGetPid(unsafeDowncast(value, to: AXUIElement.self), &pid) == .success else {
            return nil
        }
        return pid
    }

    /// Presses the window's close button, which preserves the target app's native
    /// unsaved-changes workflow. Fullscreen windows are taken out of fullscreen first
    /// (closing is ignored during the fullscreen animation).
    public static func close(_ window: TrackedWindow) {
        if let native = window.nativeWindow {
            native.performClose(nil)
            return
        }
        guard let ax = window.ax else { return }
        // main owns TrackedWindow; the AX actions queue gets the value, not the window
        let isFullscreen = window.isFullscreen
        BackgroundWork.axActionsQueue.async {
            if isFullscreen {
                try? ax.setAttribute(kAXFullscreenAttribute, false)
                BackgroundWork.axActionsQueue.asyncAfter(deadline: .now() + 1) {
                    pressCloseButton(ax)
                }
            } else {
                pressCloseButton(ax)
            }
        }
    }

    /// Graceful termination: the app runs its own unsaved-changes flow. Never
    /// emulated with injected keystrokes.
    public static func quit(_ app: TrackedApp) {
        app.quitRequested = true
        app.runningApplication.terminate()
    }

    /// Immediate termination; only reachable through the explicit, destructive,
    /// twice-confirmed Force Quit path.
    public static func forceQuit(_ app: TrackedApp) {
        app.runningApplication.forceTerminate()
    }

    private nonisolated static func pressCloseButton(_ element: AXUIElement) {
        if let closeButton = (try? element.attributes([kAXCloseButtonAttribute]))?.closeButton {
            try? closeButton.performAction(kAXPressAction)
        } else {
            // the window cannot be closed (no close button, or it vanished)
            DispatchQueue.main.async { NSSound.beep() }
        }
    }
}
