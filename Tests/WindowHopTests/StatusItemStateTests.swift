import AppKit
import Testing

@testable import WindowHopCore
@testable import WindowHopKit

/// The menu bar item's state is derived from the switcher preference and the
/// Accessibility grant, and every state must be distinguishable without color:
/// by symbol shape and by accessibility label.
struct StatusItemStateTests {
    @Test func resolutionTable() {
        #expect(StatusItemState.resolve(switcherEnabled: true, accessibilityGranted: true) == .active)
        #expect(StatusItemState.resolve(switcherEnabled: false, accessibilityGranted: true) == .paused)
        // enabling cannot help until access is granted, so missing permission wins
        #expect(
            StatusItemState.resolve(switcherEnabled: true, accessibilityGranted: false) == .accessibilityRequired)
        #expect(
            StatusItemState.resolve(switcherEnabled: false, accessibilityGranted: false) == .accessibilityRequired)
    }

    @Test func statesHaveDistinctShapesAndLabels() {
        let states = StatusItemState.allCases
        #expect(Set(states.map(\.symbolName)).count == states.count)
        #expect(Set(states.map(\.accessibilityLabel)).count == states.count)
    }

    @Test func labelsNameTheAppAndTheState() {
        for state in StatusItemState.allCases {
            #expect(state.accessibilityLabel.hasPrefix("WindowHop"))
        }
        #expect(StatusItemState.paused.accessibilityLabel.localizedCaseInsensitiveContains("paused"))
        #expect(
            StatusItemState.accessibilityRequired.accessibilityLabel
                .localizedCaseInsensitiveContains("Accessibility"))
    }

    /// Only a problem gets a row; paused shows as the unchecked toggle (#162).
    @Test func onlyMissingAccessibilityExplainsItself() {
        #expect(StatusItemState.active.statusText == nil)
        #expect(StatusItemState.paused.statusText == nil)
        #expect(StatusItemState.accessibilityRequired.statusText == "Accessibility access is off")
        #expect(StatusItemState.allCases.filter(\.offersAccessibilitySetup) == [.accessibilityRequired])
    }

    @Test func statesHaveDistinctGlyphs() {
        let states = StatusItemState.allCases
        #expect(Set(states.map(\.glyphName)).count == states.count)
        for state in states {
            #expect(state.glyphName.hasPrefix("MenuBarGlyph"))
        }
    }

    /// One stable title that follows the recorded shortcut (owner decisions D5 A, D6 A).
    @Test func toggleTitleNamesTheRecordedShortcut() {
        #expect(StatusItemState.toggleTitle(persistentShortcut: .optionTab) == "Switch Windows with ⌥⇥")
        let custom = PersistentShortcut(keyCode: KeyCode.space, modifiers: [.maskControl, .maskAlternate])
        #expect(
            StatusItemState.toggleTitle(persistentShortcut: custom) == "Switch Windows with \(custom.displayString)")
        #expect(StatusItemState.toggleTitle(persistentShortcut: nil) == "Switch Windows")
        for title in [
            StatusItemState.toggleTitle(persistentShortcut: .optionTab),
            StatusItemState.toggleTitle(persistentShortcut: nil),
        ] {
            #expect(!title.contains("Enable") && !title.contains("Disable"))
        }
    }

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
