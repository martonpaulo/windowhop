import AppKit
import Testing
import WindowHopCore
import WindowHopUI

extension SharedAppState {
    @MainActor
    struct AppDelegateMenuTests {
        @Test func appDelegateHandlesTheAppSpecificActions() {
            // the nil-target items reach the delegate only if it implements them
            let delegate = AppDelegate()
            #expect(delegate.responds(to: #selector(MainMenuActions.openAboutFromMenu(_:))))
            #expect(delegate.responds(to: #selector(MainMenuActions.openSettingsFromMenu(_:))))
            #expect(delegate.responds(to: #selector(MainMenuActions.reportIssue(_:))))
        }
    }
}
