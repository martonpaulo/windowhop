import Foundation
import Testing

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

    @Test func onlyNonActiveStatesExplainThemselves() {
        #expect(StatusItemState.active.statusText == nil)
        // paused shows as the unchecked toggle, not a problem row (#162)
        #expect(StatusItemState.paused.statusText == nil)
        #expect(StatusItemState.accessibilityRequired.statusText != nil)
        #expect(StatusItemState.allCases.filter(\.offersAccessibilitySetup) == [.accessibilityRequired])
    }

    @Test func toggleTitleNamesTheShortcutAndNeverTheState() {
        #expect(StatusItemState.toggleTitle(shortcut: .commandTab) == "Switch Windows with ⌘⇥")
        #expect(StatusItemState.toggleTitle(shortcut: .controlTab) == "Switch Windows with ⌃⇥")
    }

    /// Packaging compiles the catalog; a name without its image would fall back to
    /// the symbol in the released app and nobody would notice.
    @Test func everyStateHasItsOwnGlyphInTheCatalog() throws {
        let catalog = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Support/Assets.xcassets")
        #expect(Set(StatusItemState.allCases.map(\.glyphName)).count == StatusItemState.allCases.count)
        for state in StatusItemState.allCases {
            let contents = catalog.appending(path: "\(state.glyphName).imageset/Contents.json")
            let text = try String(contentsOf: contents, encoding: .utf8)
            #expect(text.contains("\"template-rendering-intent\": \"template\""))
        }
    }
}
