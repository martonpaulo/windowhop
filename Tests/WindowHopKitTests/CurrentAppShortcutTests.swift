import Foundation
import Testing

@testable import WindowHopKit

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// The current-app shortcut's rules (#138): its model, the session scope, the
/// conflict with Open WindowHop, and the copy that explains it.
@MainActor
struct CurrentAppShortcutTests {
    private struct FixtureLayout: KeyLabelSource {
        let characters: [UInt16: String]
        func character(forKeyCode keyCode: UInt16) -> String? { characters[keyCode] }
    }

    // MARK: - Model

    @Test func eachOptionHoldsOneNonShiftModifierAndKeepsItsRawValue() {
        #expect(CurrentAppShortcut.commandGrave.holdModifier == .maskCommand)
        #expect(CurrentAppShortcut.optionGrave.holdModifier == .maskAlternate)
        #expect(CurrentAppShortcut.controlGrave.holdModifier == .maskControl)
        // stored in UserDefaults: renaming a case would lose the user's choice
        #expect(CurrentAppShortcut.allCases.map(\.rawValue) == ["commandGrave", "optionGrave", "controlGrave"])
    }

    /// `ShortcutFormatter.keyLabels` is process-wide; this test runs on the main
    /// actor and restores the ANSI table before it returns (docs/testing.md).
    @Test func displayNameFollowsTheKeyboardLayout() {
        defer { ShortcutFormatter.keyLabels = ANSIKeyLabels() }
        ShortcutFormatter.keyLabels = FixtureLayout(characters: [UInt16(KeyCode.grave): "<"])
        for option in CurrentAppShortcut.allCases {
            #expect(option.displayName == ShortcutFormatter.chord(modifiers: option.holdModifier, keyCode: 50))
            #expect(option.displayName.hasSuffix("<"), "\(option.displayName)")
        }
    }

    // MARK: - Scope

    @Test func scopeIncludesOnlyItsOwnProcess() {
        #expect(SwitcherScope.allWindows.includes(processID: 42))
        #expect(SwitcherScope.allWindows.includes(processID: nil))
        #expect(SwitcherScope.application(pid: 42).includes(processID: 42))
        #expect(!SwitcherScope.application(pid: 42).includes(processID: 7))
        #expect(!SwitcherScope.application(pid: 42).includes(processID: nil))
    }

    // MARK: - Session state

    private static let app = SwitcherScope.application(pid: 42)

    private func openScoped(count: Int = 3) -> SwitcherState {
        var state = SwitcherState()
        _ = state.trigger(backward: false, itemCount: count, scope: Self.app)
        return state
    }

    @Test func openingAScopedSessionSetsItsScope() {
        var state = SwitcherState()
        #expect(state.trigger(backward: false, itemCount: 3, scope: Self.app) == .show(selectedIndex: 1))
        #expect(state.scope == Self.app)
    }

    @Test func oneWindowOpensAndZeroOpensNothing() {
        var one = SwitcherState()
        #expect(one.trigger(backward: false, itemCount: 1, scope: Self.app) == .show(selectedIndex: 0))
        var zero = SwitcherState()
        #expect(zero.trigger(backward: false, itemCount: 0, scope: Self.app) == .none)
        #expect(!zero.isActive)
        #expect(zero.scope == .allWindows)
    }

    @Test func steppingAndTriggeringKeepTheScope() {
        var state = openScoped()
        _ = state.step(backward: false)
        _ = state.arrow(.left)
        #expect(state.trigger(backward: true, itemCount: 3) == .select(index: 0))
        #expect(state.trigger(backward: false, itemCount: 3, scope: .allWindows) == .select(index: 1))
        #expect(state.scope == Self.app, "a trigger during the session never changes its scope")
    }

    @Test func forwardAndBackwardStepping() {
        var state = openScoped(count: 3)
        #expect(state.step(backward: false) == .select(index: 2))
        #expect(state.step(backward: false) == .select(index: 0))
        #expect(state.step(backward: true) == .select(index: 2))
    }

    @Test func everyEndingRestoresAllWindows() {
        let endings: [(String, (inout SwitcherState) -> Void)] = [
            ("release", { _ = $0.modifierReleased() }),
            ("escape", { _ = $0.escape() }),
            ("return", { _ = $0.returnKey() }),
            ("outside click", { _ = $0.outsideClick() }),
            ("item click", { _ = $0.itemClicked(index: 0) }),
            ("empty list", { _ = $0.listChanged(itemCount: 0, preferredIndex: nil) }),
            ("teardown", { _ = $0.teardown() }),
            ("reset", { $0.reset() }),
        ]
        for (name, end) in endings {
            var state = openScoped()
            end(&state)
            #expect(!state.isActive, "\(name)")
            #expect(state.scope == .allWindows, "\(name)")
        }
    }

    @Test func reconciliationKeepsTheScope() {
        var state = openScoped()
        #expect(state.listChanged(itemCount: 2, preferredIndex: 1) == .select(index: 1))
        #expect(state.scope == Self.app)
    }

    @Test func aCloseConfirmationKeepsTheScopeInTheStickySession() {
        var state = openScoped()
        _ = state.deleteKey()
        _ = state.confirmationFinished()
        #expect(state.phase == .sticky)
        #expect(state.scope == Self.app)
    }

    @Test func openWindowHopAlwaysListsAllWindows() {
        var state = SwitcherState()
        _ = state.openPersistent(itemCount: 3)
        #expect(state.scope == .allWindows)
    }

    // MARK: - Conflicts with Open WindowHop

    private static let commandGrave = PersistentShortcut(keyCode: KeyCode.grave, modifiers: .maskCommand)

    @Test func openWindowHopOnTheCurrentAppChordConflicts() {
        let shiftCommandGrave = PersistentShortcut(
            keyCode: KeyCode.grave, modifiers: [.maskCommand, .maskShift])
        let optionGrave = PersistentShortcut(keyCode: KeyCode.grave, modifiers: .maskAlternate)
        #expect(
            Self.commandGrave.validate(against: .commandTab, currentApp: .commandGrave)
                == .conflictsWithCurrentAppShortcut)
        #expect(
            shiftCommandGrave.validate(against: .commandTab, currentApp: .commandGrave)
                == .conflictsWithCurrentAppShortcut, "Shift reverses inside the session")
        #expect(optionGrave.validate(against: .commandTab, currentApp: .commandGrave) == nil)
        #expect(Self.commandGrave.validate(against: .commandTab, currentApp: nil) == nil, "Off never conflicts")
        #expect(
            PersistentShortcut.optionTab.validate(against: .commandTab, currentApp: .optionGrave) == nil,
            "another key never conflicts")
    }

    @Test func recordingTheCurrentAppChordIsRejected() {
        #expect(
            Self.commandGrave.assessCapture(
                against: .commandTab, currentApp: .commandGrave, current: nil, systemShortcuts: [],
                labels: ANSIKeyLabels())
                == .reject(.conflictsWithCurrentAppShortcut))
        #expect(
            Self.commandGrave.assessCapture(
                against: .commandTab, currentApp: nil, current: nil, systemShortcuts: [],
                labels: ANSIKeyLabels()) == .accept)
    }

    // MARK: - Copy

    private func guide(_ currentApp: CurrentAppShortcut?) -> SwitchingGuide {
        SwitchingGuide(
            switcherShortcut: .commandTab, persistentShortcut: .optionTab,
            currentAppShortcut: currentApp, enabled: true)
    }

    @Test func eachOptionsHintNamesItsHoldModifier() {
        let grave = ShortcutFormatter.keySymbol(for: KeyCode.grave)
        for option in CurrentAppShortcut.allCases {
            let hint = guide(option).currentAppHint
            let glyph = ShortcutFormatter.modifierSymbols(option.holdModifier)
            let spoken = ShortcutFormatter.spokenModifiers(option.holdModifier)
            #expect(
                hint.display
                    == "Hold \(glyph) and press the \(grave) key to step through the current app's windows. Release \(glyph) to switch."
            )
            #expect(hint.spoken.hasPrefix("Hold \(spoken) and press "), "\(hint.spoken)")
            #expect(!hint.spoken.contains(glyph), "the spoken form has no glyphs")
        }
    }

    /// The session key table lists ` as Previous window; in a current-app
    /// session it goes forward, so a note says so while the shortcut is on.
    @Test func keysNoteExplainsGraveInTheCurrentAppSessionOnlyWhileOn() {
        let grave = ShortcutFormatter.keySymbol(for: KeyCode.grave)
        let shiftGrave = ShortcutFormatter.chord(modifiers: .maskShift, keyCode: KeyCode.grave)
        let note = guide(.commandGrave).currentAppKeysNote
        #expect(
            note?.display
                == "In the current app's windows, \(grave) goes to the next window and \(shiftGrave) to the previous one."
        )
        #expect(note?.spoken.contains(shiftGrave) == false)
        #expect(guide(nil).currentAppKeysNote == nil)
    }

    @Test func clearingOpenWindowHopNamesTheChordItLost() {
        let optionGrave = PersistentShortcut(keyCode: KeyCode.grave, modifiers: .maskAlternate)
        #expect(
            optionGrave.clearedForCurrentAppExplanation
                == "Open WindowHop used \(optionGrave.displayString), which now switches windows of the current app. Record a new shortcut for Open WindowHop."
        )
    }

    @Test func offHintSaysTheNativeShortcutWorks() {
        let hint = guide(nil).currentAppHint
        let native = ShortcutFormatter.chord(modifiers: .maskCommand, keyCode: KeyCode.grave)
        #expect(hint.display == "Off. \(native) works as in macOS.")
        #expect(!hint.spoken.contains("⌘"))
    }
}
