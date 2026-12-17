import Foundation

/// The order of a window switch: the app's activation is requested first and
/// never waits for the target app, then the Accessibility steps (main window,
/// raise, tab) run on their own queue (#196).
///
/// Every Accessibility call is answered by the target app and can wait for the
/// messaging timeout, about 1 s each, so a busy app delayed the activation by up
/// to about 2 s when the activation came after them. The native switcher makes
/// one request to the window server and does not wait either.
public enum ActivationSequence {
    /// Calls `requestActivation` at once on the calling thread, then hands
    /// `accessibilitySteps` to `enqueue` and returns without waiting for them.
    public static func run(
        requestActivation: () -> Void,
        enqueue: (@escaping @Sendable () -> Void) -> Void,
        accessibilitySteps: @escaping @Sendable () -> Void
    ) {
        requestActivation()
        enqueue(accessibilitySteps)
    }
}
