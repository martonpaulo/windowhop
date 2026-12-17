import AppKit
import Testing

@testable import WindowHopAccessibility

extension SharedAppState {
    /// Every activation makes earlier pending fall-backs stale, WindowHop's own
    /// window included (#174). The own-window presentation is stubbed, so no
    /// window is shown or keyed and the test process never becomes frontmost.
    @MainActor
    final class WindowActionsTests {
        private let realPresent = WindowActions.presentOwnWindow

        isolated deinit {
            WindowActions.presentOwnWindow = realPresent
        }

        @Test func activatingTheOwnWindowMakesAnEarlierFallBackStale() {
            var presented: [NSWindow] = []
            WindowActions.presentOwnWindow = { native, completion in
                presented.append(native)
                completion?()
            }
            let settings = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                styleMask: [.titled], backing: .buffered, defer: true)
            settings.isReleasedWhenClosed = false
            // the generation another app's activation captured for its fall-back
            let earlier = WindowActions.activationGeneration

            WindowActions.activate(TrackedWindow(settingsWindow: settings))

            #expect(presented == [settings])
            #expect(
                WindowActions.activationGeneration != earlier,
                "the other app's fall-back would still run and cover Settings")
            #expect(!settings.isVisible)
        }
    }
}
