import AppKit
import ApplicationServices
import WindowHopKit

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
    private(set) static var activationGeneration = 0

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
        activationGeneration &+= 1
        if let native = window.nativeWindow {
            // own Settings window (see presentOwnWindow)
            presentOwnWindow(native, completion)
            return
        }
        guard let ax = window.ax, let app = window.app else {
            completion?()
            return
        }
        // Raise the one window, then activate its app. kAXFrontmostAttribute on the
        // application brings forward every window of the app on every display, so a
        // same-app window on another display jumped in front too (#41, measured with
        // a two-display probe). activate() raises only the main and key windows. It is
        // cooperative and can be refused, so the AX attribute stays as a fall-back
        // when the app in front before the switch still is after a short wait.
        // Only the newest activation may fall back: after two quick switches, the
        // first one's check would otherwise pull focus back to its app.
        let generation = activationGeneration
        let pid = app.runningApplication.processIdentifier
        // The app's activation is requested first and never waits for the target
        // app: each Accessibility call below can wait for the messaging timeout
        // when that app is busy, which delayed the switch by up to about 2 s (#196).
        // The raise follows on the actions queue; activate() fronts the app's main
        // and key windows, so a same-app window on another display stays put (#41).
        // Read before anything changes, to tell a refused switch from a third
        // app that the person brought forward meanwhile (#197).
        let previousPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        ActivationSequence.run(
            requestActivation: { app.runningApplication.activate() },
            enqueue: { BackgroundWork.axActionsQueue.async(execute: $0) },
            accessibilitySteps: {
                try? ax.setAttribute(kAXMainAttribute, true)
                try? ax.performAction(kAXRaiseAction)
                // after the raise: each native tab is a window of its own, and raising
                // the group's earlier window would select its tab again. A tab that is
                // already selected is left alone, and a closed one answers with an error.
                if let tab, (try? tab.attributes([kAXValueAttribute]))?.number != 1 {
                    try? tab.performAction(kAXPressAction)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + ActivationFallback.delay) {
                    guard generation == activationGeneration else {
                        completion?()
                        return
                    }
                    BackgroundWork.axActionsQueue.async {
                        if ActivationFallback.isNeeded(
                            focusedPID: focusedApplicationPID(), previousPID: previousPID, targetPID: pid)
                        {
                            try? app.axElement.setAttribute(kAXFrontmostAttribute, true)
                            Log.store(.activationFallback(pid: pid))
                        }
                        DispatchQueue.main.async { completion?() }
                    }
                }
            })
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
