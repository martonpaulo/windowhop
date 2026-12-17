import AppKit
import Testing

@testable import WindowHopKit

struct StatusItemSymbolTests {
    /// Guards the deployment floor: a symbol missing on the running macOS
    /// would leave the menu bar item blank.
    @Test func everySymbolResolves() {
        for state in StatusItemState.allCases {
            #expect(
                NSImage(systemSymbolName: state.symbolName, accessibilityDescription: nil) != nil, "\(state.symbolName)"
            )
        }
    }
}
