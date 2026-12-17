import Foundation
import Testing

@testable import WindowHopKit

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

struct EventTapInterceptionTests {
    @Test func commandTabSequenceIsFullyConsumedAndReleasesOnModifierChange() {
        var state = EventTapInterceptionState(
            mode: .watching,
            holdModifier: .maskCommand,
            persistentShortcut: .optionTab)

        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .trigger(backward: false)))
        #expect(
            state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: .maskCommand) == .consume)
        #expect(
            state.decide(type: .flagsChanged, keyCode: 55, flags: [])
                == EventTapDecision(disposition: .pass, input: .modifierReleased))
    }

    @Test func reverseAndRepeatedCyclingNeverLeaksToNativeSwitcher() {
        var state = EventTapInterceptionState(
            mode: .watching,
            holdModifier: .maskCommand,
            persistentShortcut: .optionTab)
        let reverseFlags: CGEventFlags = [.maskCommand, .maskShift]

        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: reverseFlags)
                == EventTapDecision(disposition: .consume, input: .trigger(backward: true)))
        #expect(
            state.decide(
                type: .keyUp, keyCode: KeyCode.tab,
                flags: reverseFlags) == .consume)
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .step(backward: false, isRepeat: false)))
        #expect(
            state.decide(
                type: .keyUp, keyCode: KeyCode.tab,
                flags: .maskCommand) == .consume)
    }

    /// A held Tab or ` reaches the session as a repeat; the press that follows does not (#195).
    @Test func aHeldTriggerKeyIsMarkedAsARepeat() {
        var state = EventTapInterceptionState(mode: .sessionHeld)
        for (keyCode, backward) in [(KeyCode.tab, false), (KeyCode.grave, true)] {
            for isRepeat in [true, false] {
                let decision = state.decide(type: .keyDown, keyCode: keyCode, flags: .maskCommand, isRepeat: isRepeat)
                #expect(decision.input == .step(backward: backward, isRepeat: isRepeat))
            }
        }
    }

    /// Native ⌘Tab steps back with ⌘` (#135): the key macOS binds ⌘` to, key code 50.
    @Test func graveStepsBackwardInAHeldCommandTabSession() {
        var state = EventTapInterceptionState(
            mode: .watching,
            holdModifier: .maskCommand,
            persistentShortcut: .optionTab)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
        _ = state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: .maskCommand)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
        _ = state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: .maskCommand)

        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .step(backward: true, isRepeat: false)))
        #expect(state.decide(type: .keyUp, keyCode: KeyCode.grave, flags: .maskCommand) == .consume)
    }

    /// Outside a session ⌘` stays the system's (next window of the front app).
    @Test func graveIsNeverConsumedOutsideASession() {
        for mode in [TapMode.watching, .off, .passthrough] {
            var state = EventTapInterceptionState(
                mode: mode,
                holdModifier: .maskCommand,
                persistentShortcut: .optionTab)
            for flags: CGEventFlags in [[], .maskCommand, [.maskCommand, .maskShift]] {
                #expect(state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: flags) == .pass)
                #expect(state.decide(type: .keyUp, keyCode: KeyCode.grave, flags: flags) == .pass)
            }
            #expect(state.suppressedKeyUps.isEmpty)
        }
    }

    @Test func graveWithAForeignModifierPasses() {
        var state = EventTapInterceptionState(
            mode: .watching,
            holdModifier: .maskCommand,
            persistentShortcut: .optionTab)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)

        for flags: CGEventFlags in [[.maskCommand, .maskAlternate], .maskControl] {
            #expect(state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: flags) == .pass)
        }
    }

    @Test func rapidSessionEndStillConsumesOwnedKeyUp() {
        var state = EventTapInterceptionState(
            mode: .watching,
            holdModifier: .maskCommand,
            persistentShortcut: .optionTab)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
        state.mode = .watching

        #expect(
            state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: .maskCommand) == .consume)
        #expect(
            state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: .maskCommand) == .pass)
    }

    @Test func onlyConfiguredChordIsInterceptedWhileWatching() {
        var state = EventTapInterceptionState(
            mode: .watching,
            holdModifier: .maskCommand,
            persistentShortcut: .optionTab)

        #expect(
            state.decide(
                type: .keyDown, keyCode: KeyCode.tab,
                flags: .maskControl) == .pass)
        #expect(
            state.decide(
                type: .keyDown, keyCode: KeyCode.comma,
                flags: .maskCommand) == .pass)
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskAlternate)
                == EventTapDecision(disposition: .consume, input: .openPersistent))
    }

    @Test func stoppingResetsSuppressedReleasesAndInterception() {
        var state = EventTapInterceptionState(
            mode: .watching,
            holdModifier: .maskCommand,
            persistentShortcut: .optionTab)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
        state.reset()

        #expect(state.mode == .off)
        #expect(state.suppressedKeyUps.isEmpty)
        #expect(
            state.decide(
                type: .keyUp, keyCode: KeyCode.tab,
                flags: .maskCommand) == .pass)
    }

    // MARK: - Shortcut recording (#83)

    private func watchingState(recording: Bool) -> EventTapInterceptionState {
        EventTapInterceptionState(
            mode: .watching,
            holdModifier: .maskCommand,
            persistentShortcut: .optionTab,
            isRecordingShortcut: recording)
    }

    /// Without the recording flag the tap owns both chords, so a keyDown the
    /// recorder waits for would never be delivered to the app.
    @Test func watchingConsumesBothChordsWhenNotRecording() {
        var persistent = watchingState(recording: false)
        #expect(
            persistent.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskAlternate)
                == EventTapDecision(disposition: .consume, input: .openPersistent))

        var held = watchingState(recording: false)
        #expect(
            held.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .trigger(backward: false)))
    }

    @Test func recordingPassesBothChordsWithoutOwningTheirRelease() {
        var state = watchingState(recording: true)

        for flags: CGEventFlags in [.maskAlternate, .maskCommand, [.maskCommand, .maskShift]] {
            #expect(state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: flags) == .pass)
            #expect(state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: flags) == .pass)
        }
        #expect(state.mode == .watching, "no session starts while recording")
        #expect(state.suppressedKeyUps.isEmpty, "nothing enters the key-up ledger")
    }

    @Test func releaseOwnedBeforeRecordingIsStillConsumed() {
        var state = watchingState(recording: false)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskAlternate)
        state.mode = .watching
        state.isRecordingShortcut = true

        #expect(
            state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: .maskAlternate) == .consume)
        #expect(state.suppressedKeyUps.isEmpty)
    }

    @Test func endingRecordingRestoresInterception() {
        var state = watchingState(recording: true)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskAlternate)
        state.isRecordingShortcut = false

        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskAlternate)
                == EventTapDecision(disposition: .consume, input: .openPersistent))
    }

    @Test func resetKeepsTheRecorderOwnedFlag() {
        var state = watchingState(recording: true)
        state.reset()
        state.mode = .watching

        #expect(state.isRecordingShortcut)
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand) == .pass)
    }

    @Test func flagsChangedPassesWhetherOrNotRecording() {
        for recording in [false, true] {
            for mode: TapMode in [.off, .watching, .sessionHeld, .sessionSticky, .passthrough] {
                var state = watchingState(recording: recording)
                state.mode = mode
                for flags: CGEventFlags in [[], .maskCommand, .maskAlternate] {
                    #expect(
                        state.decide(type: .flagsChanged, keyCode: 55, flags: flags).disposition == .pass,
                        "flagsChanged is never consumed (\(mode), recording \(recording))")
                }
            }
        }
    }

    // MARK: - Session keys and foreign modifiers (#76)

    private struct Session {
        let name: String
        let mode: TapMode
        let holdModifier: CGEventFlags
        let persistentShortcut: PersistentShortcut
        let owner: CGEventFlags
        /// Whether a key carrying ⌃⌥ (the default VoiceOver modifiers) still
        /// belongs to the session.
        let ownsControlOption: Bool
        /// Set for a session the current-app shortcut opened (#138).
        var currentAppShortcut: CurrentAppShortcut?

        func state() -> EventTapInterceptionState {
            guard let currentAppShortcut else {
                return EventTapInterceptionState(
                    mode: mode, holdModifier: holdModifier,
                    persistentShortcut: persistentShortcut)
            }
            var state = EventTapInterceptionState(
                mode: .watching, holdModifier: holdModifier,
                persistentShortcut: persistentShortcut, currentAppShortcut: currentAppShortcut)
            _ = state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: currentAppShortcut.holdModifier)
            _ = state.decide(type: .keyUp, keyCode: KeyCode.grave, flags: currentAppShortcut.holdModifier)
            return state
        }
    }

    private static let keyK: Int64 = 40

    private static let sessions = [
        Session(
            name: "held ⌘Tab", mode: .sessionHeld, holdModifier: .maskCommand,
            persistentShortcut: .optionTab, owner: .maskCommand, ownsControlOption: false),
        Session(
            name: "held ⌃Tab", mode: .sessionHeld, holdModifier: .maskControl,
            persistentShortcut: .optionTab, owner: .maskControl, ownsControlOption: false),
        Session(
            name: "sticky ⌥Tab", mode: .sessionSticky, holdModifier: .maskCommand,
            persistentShortcut: .optionTab, owner: .maskAlternate, ownsControlOption: false),
        // documented overlap: an Open WindowHop chord made of ⌃⌥ owns ⌃⌥ keys
        Session(
            name: "sticky ⌃⌥K", mode: .sessionSticky, holdModifier: .maskCommand,
            persistentShortcut: PersistentShortcut(
                keyCode: keyK,
                modifiers: [.maskControl, .maskAlternate]),
            owner: [.maskControl, .maskAlternate], ownsControlOption: true),
        Session(
            name: "held ⌥` current-app", mode: .sessionHeld, holdModifier: .maskCommand,
            persistentShortcut: .optionTab, owner: .maskAlternate, ownsControlOption: false,
            currentAppShortcut: .optionGrave),
    ]

    /// Every key a session handles, with the input it produces when matched.
    private static func sessionKeys(sticky: Bool, currentApp: Bool, flags: CGEventFlags)
        -> [(name: String, keyCode: Int64, input: SwitcherInputEvent?)]
    {
        [
            ("Tab", KeyCode.tab, .step(backward: flags.contains(.maskShift), isRepeat: false)),
            ("Escape", KeyCode.escape, .escape),
            ("Return", KeyCode.returnKey, .returnKey),
            ("Enter", KeyCode.keypadEnter, .returnKey),
            ("Space", KeyCode.space, sticky ? .spaceKey : nil),
            ("Up", KeyCode.upArrow, .arrow(.up)),
            ("Down", KeyCode.downArrow, .arrow(.down)),
            ("Left", KeyCode.leftArrow, .arrow(.left)),
            ("Right", KeyCode.rightArrow, .arrow(.right)),
            ("Delete", KeyCode.delete, .deleteKey),
            ("Forward Delete", KeyCode.forwardDelete, .deleteKey),
            // the trigger key of a current-app session, step-back elsewhere
            ("Grave", KeyCode.grave, .step(backward: !currentApp || flags.contains(.maskShift), isRepeat: false)),
        ]
    }

    @Test func sessionKeyDispositionMatrix() {
        let controlOption: CGEventFlags = [.maskControl, .maskAlternate]
        for session in Self.sessions {
            let variants: [(name: String, flags: CGEventFlags, owned: Bool)] = [
                ("plain", [], true),
                ("shift", .maskShift, true),
                ("owner", session.owner, true),
                ("owner+shift", session.owner.union(.maskShift), true),
                ("⌃⌥", controlOption, session.ownsControlOption),
                ("⌃⌥⇧", controlOption.union(.maskShift), session.ownsControlOption),
                ("caps lock", .maskAlphaShift, true),
                ("fn+keypad", [.maskSecondaryFn, .maskNumericPad], true),
            ]
            let sticky = session.mode == .sessionSticky
            for variant in variants {
                for key in Self.sessionKeys(
                    sticky: sticky, currentApp: session.currentAppShortcut != nil, flags: variant.flags)
                {
                    let label = "\(session.name), \(variant.name) \(key.name)"
                    var state = session.state()
                    let down = state.decide(type: .keyDown, keyCode: key.keyCode, flags: variant.flags)
                    let up = state.decide(type: .keyUp, keyCode: key.keyCode, flags: variant.flags)
                    if session.persistentShortcut.matches(keyCode: key.keyCode, flags: variant.flags) {
                        // re-pressing the Open WindowHop chord is swallowed, not an input
                        #expect(down == .consume, "\(label)")
                        #expect(up == .consume, "\(label)")
                    } else if variant.owned, let input = key.input {
                        #expect(down == EventTapDecision(disposition: .consume, input: input), "\(label)")
                        #expect(up == .consume, "\(label)")
                    } else {
                        #expect(down == .pass, "\(label)")
                        #expect(up == .pass, "\(label)")
                    }
                    #expect(state.suppressedKeyUps.isEmpty, "\(label)")
                    // these four end it in the tap at once (#177), every other key keeps it open
                    let ends = down.input != nil && ["Escape", "Return", "Enter", "Space"].contains(key.name)
                    #expect(state.mode == (ends ? .watching : session.mode), "\(label): the session's state")
                }
                var state = session.state()
                #expect(
                    state.decide(
                        type: .flagsChanged, keyCode: 59,
                        flags: variant.flags
                    ).disposition == .pass, "\(session.name): flagsChanged \(variant.name) passes")
            }
        }
    }

    @Test func voiceOverChordsPassInDefaultSessions() {
        var held = Self.sessions[0].state()
        #expect(
            held.decide(
                type: .keyDown, keyCode: KeyCode.rightArrow,
                flags: [.maskControl, .maskAlternate]) == .pass)
        #expect(
            held.decide(
                type: .keyDown, keyCode: KeyCode.rightArrow,
                flags: .maskCommand) == EventTapDecision(disposition: .consume, input: .arrow(.right)),
            "held ⌘ + arrow still navigates")

        var sticky = Self.sessions[2].state()
        #expect(
            sticky.decide(
                type: .keyDown, keyCode: KeyCode.space,
                flags: [.maskControl, .maskAlternate]) == .pass)
        #expect(
            sticky.decide(type: .keyDown, keyCode: KeyCode.space, flags: [])
                == EventTapDecision(disposition: .consume, input: .spaceKey))
    }

    @Test func switcherTriggerStepsInAStickySession() {
        var state = Self.sessions[2].state()
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .step(backward: false, isRepeat: false)))
        #expect(
            state.decide(
                type: .keyDown, keyCode: KeyCode.tab,
                flags: [.maskCommand, .maskShift])
                == EventTapDecision(disposition: .consume, input: .step(backward: true, isRepeat: false)))
        #expect(
            state.decide(
                type: .keyDown, keyCode: KeyCode.tab,
                flags: [.maskCommand, .maskControl]) == .pass)
    }

    @Test func settingsChordRequiresCommandAndNoForeignModifier() {
        let settings = EventTapDecision(disposition: .consume, input: .openSettings)
        var held = Self.sessions[0].state()
        #expect(
            held.decide(type: .keyDown, keyCode: KeyCode.comma, flags: .maskCommand) == settings)

        let cases: [(CGEventFlags, EventTapDecision)] = [
            (.maskCommand, settings),
            ([.maskCommand, .maskAlternate], settings),
            ([.maskCommand, .maskShift], settings),
            ([.maskCommand, .maskControl], .pass),
            ([.maskControl, .maskAlternate], .pass),
            ([], .pass),
        ]
        for (flags, expected) in cases {
            var sticky = Self.sessions[2].state()
            #expect(
                sticky.decide(type: .keyDown, keyCode: KeyCode.comma, flags: flags) == expected,
                "sticky ⌥Tab, comma with \(flags.rawValue)")
        }
    }

    // MARK: - Key-up ownership after a tap interruption (#84)
    //
    // While the tap is disabled (timeout, user input, or sleep before the wake re-arm),
    // events bypass it. A missed delivery is modelled by not feeding that event.

    /// Opens a session with Tab plus `flags` and loses the owned Tab key-up.
    private func missedOwnedTabKeyUp(openedWith flags: CGEventFlags) -> EventTapInterceptionState {
        var state = watchingState(recording: false)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: flags)
        #expect(state.suppressedKeyUps == [KeyCode.tab])
        return state
    }

    @Test func missedHeldKeyUpHealsAtTheNextPlainPress() {
        var state = missedOwnedTabKeyUp(openedWith: .maskCommand)
        #expect(state.mode == .sessionHeld)
        state.mode = .watching  // the held session ended

        #expect(state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: []) == .pass)
        #expect(
            state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: []) == .pass,
            "a plain Tab release belongs to the app that got its key-down")
        #expect(state.suppressedKeyUps.isEmpty)
    }

    @Test func missedStickyKeyUpHealsAtTheNextPlainPress() {
        var state = missedOwnedTabKeyUp(openedWith: .maskAlternate)
        #expect(state.mode == .sessionSticky)
        state.mode = .watching  // the sticky session ended with Return

        #expect(state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: []) == .pass)
        #expect(state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: []) == .pass)
        #expect(state.suppressedKeyUps.isEmpty)
    }

    @Test func missedKeyUpDoesNotSwallowTheNativeCommandTabRelease() {
        var state = missedOwnedTabKeyUp(openedWith: .maskCommand)
        state.mode = .off  // switcher disabled or permission lost

        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand) == .pass)
        #expect(
            state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: .maskCommand) == .pass,
            "the native switcher gets both halves of ⌘Tab")
    }

    @Test func missedKeyUpInsideAHeldSessionStillOwnsTheNextPair() {
        var state = missedOwnedTabKeyUp(openedWith: .maskCommand)

        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .step(backward: false, isRepeat: false)))
        state.mode = .watching  // modifier released between the halves
        #expect(
            state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: .maskCommand) == .consume,
            "no orphaned Tab release reaches the native switcher")
        #expect(state.suppressedKeyUps.isEmpty)
    }

    @Test func releaseOfARepeatThatPassedAfterTheSessionEndedPasses() {
        var state = EventTapInterceptionState(
            mode: .sessionHeld, holdModifier: .maskCommand,
            persistentShortcut: .optionTab)
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.rightArrow, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .arrow(.right)))
        state.mode = .watching
        // autorepeat continues after the session ended, and the app receives it
        #expect(state.decide(type: .keyDown, keyCode: KeyCode.rightArrow, flags: []) == .pass)
        #expect(
            state.decide(type: .keyUp, keyCode: KeyCode.rightArrow, flags: []) == .pass,
            "the app that received the repeats also receives the release")
    }

    @Test func anotherKeysPressLeavesOwnershipAlone() {
        var state = missedOwnedTabKeyUp(openedWith: .maskCommand)
        state.mode = .watching

        #expect(state.decide(type: .keyDown, keyCode: KeyCode.escape, flags: []) == .pass)
        #expect(state.suppressedKeyUps == [KeyCode.tab])
    }
}

// MARK: - Current-app shortcut (#138)

extension EventTapInterceptionTests {
    private func currentAppState(
        _ shortcut: CurrentAppShortcut? = .commandGrave, recording: Bool = false
    ) -> EventTapInterceptionState {
        EventTapInterceptionState(
            mode: .watching, holdModifier: .maskCommand, persistentShortcut: .optionTab,
            currentAppShortcut: shortcut, isRecordingShortcut: recording)
    }

    @Test func currentAppChordOpensAHeldSessionWithItsKeyUpConsumed() {
        var state = currentAppState()
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .triggerCurrentApp(backward: false)))
        #expect(state.mode == .sessionHeld)
        #expect(state.sessionKind == .currentApplication)
        #expect(state.decide(type: .keyUp, keyCode: KeyCode.grave, flags: .maskCommand) == .consume)

        var backward = currentAppState()
        #expect(
            backward.decide(type: .keyDown, keyCode: KeyCode.grave, flags: [.maskCommand, .maskShift])
                == EventTapDecision(disposition: .consume, input: .triggerCurrentApp(backward: true)))
    }

    @Test func currentAppChordPassesWhenOffForeignOrRecording() {
        var off = currentAppState(nil)
        #expect(off.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskCommand) == .pass)
        var foreign = currentAppState()
        #expect(
            foreign.decide(type: .keyDown, keyCode: KeyCode.grave, flags: [.maskCommand, .maskAlternate])
                == .pass)
        var recording = currentAppState(recording: true)
        #expect(recording.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskCommand) == .pass)
        for state in [off, foreign, recording] {
            #expect(state.mode == .watching)
            #expect(state.suppressedKeyUps.isEmpty)
        }
    }

    @Test func aCurrentAppSessionReleasesOnItsOwnModifierOnly() {
        var state = currentAppState(.optionGrave)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskAlternate)
        #expect(state.sessionHoldModifier == .maskAlternate)
        #expect(
            state.decide(type: .flagsChanged, keyCode: 55, flags: .maskAlternate) == .pass,
            "⌘ released while ⌥ stays down keeps the session")
        #expect(
            state.decide(type: .flagsChanged, keyCode: 58, flags: [])
                == EventTapDecision(disposition: .pass, input: .modifierReleased))

        // the controller ends the session; the next ⌘Tab releases on ⌘ again
        state.mode = .watching
        _ = state.decide(type: .keyUp, keyCode: KeyCode.grave, flags: [])
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
        #expect(state.sessionHoldModifier == .maskCommand, "no hold modifier leaks into the next session")
        #expect(state.sessionKind == .allWindows)
        #expect(
            state.decide(type: .flagsChanged, keyCode: 58, flags: .maskAlternate)
                == EventTapDecision(disposition: .pass, input: .modifierReleased))
    }

    @Test func graveStepsForwardAndShiftGraveBackInACurrentAppSession() {
        var state = currentAppState()
        _ = state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskCommand)
        _ = state.decide(type: .keyUp, keyCode: KeyCode.grave, flags: .maskCommand)
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .step(backward: false, isRepeat: false)))
        _ = state.decide(type: .keyUp, keyCode: KeyCode.grave, flags: .maskCommand)
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: [.maskCommand, .maskShift])
                == EventTapDecision(disposition: .consume, input: .step(backward: true, isRepeat: false)))
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .step(backward: false, isRepeat: false)),
            "Tab keeps stepping forward")
    }

    /// After a close confirmation the session turns sticky; its own chord keeps stepping.
    @Test func currentAppChordKeepsSteppingAfterTheSessionTurnsSticky() {
        var state = currentAppState()
        _ = state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskCommand)
        _ = state.decide(type: .keyUp, keyCode: KeyCode.grave, flags: .maskCommand)
        state.mode = .sessionSticky
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .step(backward: false, isRepeat: false)))
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: [.maskCommand, .maskShift])
                == EventTapDecision(disposition: .consume, input: .step(backward: true, isRepeat: false)))
    }

    @Test func inAnAllWindowsSessionGraveStepsBackAndAForeignCurrentAppChordIsSwallowed() {
        var state = currentAppState(.optionGrave)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .step(backward: true, isRepeat: false)), "#135")
        _ = state.decide(type: .keyUp, keyCode: KeyCode.grave, flags: .maskCommand)
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: [.maskCommand, .maskAlternate])
                == .consume, "⌥` while ⌘Tab is held is WindowHop's chord: no input, no leak")
        #expect(
            state.decide(type: .keyUp, keyCode: KeyCode.grave, flags: [.maskCommand, .maskAlternate])
                == .consume)
        #expect(state.sessionKind == .allWindows, "the scope never changes mid-session")
    }

    /// Zero eligible windows: the chord is consumed, the controller returns the
    /// tap to watching, and the next press triggers again.
    @Test func aCurrentAppTriggerThatOpensNothingLeavesTheTapReady() {
        var state = currentAppState()
        _ = state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskCommand)
        state.mode = .watching
        #expect(state.decide(type: .keyUp, keyCode: KeyCode.grave, flags: .maskCommand) == .consume)
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.grave, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .triggerCurrentApp(backward: false)))
    }
}

// MARK: - Window letters (#139)

extension EventTapInterceptionTests {
    private static let keyJ: Int64 = 38

    private func lettersSession(_ letters: Set<Int64> = [38]) -> EventTapInterceptionState {
        var state = EventTapInterceptionState(
            mode: .watching, holdModifier: .maskCommand, persistentShortcut: .optionTab)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
        _ = state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: .maskCommand)
        state.windowShortcutKeyCodes = letters
        return state
    }

    @Test func aShownLetterIsConsumedWithItsKeyUp() {
        for flags: CGEventFlags in [.maskCommand, [.maskCommand, .maskShift]] {
            var state = lettersSession()
            #expect(
                state.decide(type: .keyDown, keyCode: Self.keyJ, flags: flags)
                    == EventTapDecision(disposition: .consume, input: .windowShortcut(keyCode: Self.keyJ)))
            #expect(state.decide(type: .keyUp, keyCode: Self.keyJ, flags: flags) == .consume)
        }
    }

    @Test func aLetterWithAForeignModifierOrNotShownPasses() {
        var foreign = lettersSession()
        #expect(foreign.decide(type: .keyDown, keyCode: Self.keyJ, flags: [.maskCommand, .maskAlternate]) == .pass)
        var beforeReveal = lettersSession([])
        #expect(beforeReveal.decide(type: .keyDown, keyCode: Self.keyJ, flags: .maskCommand) == .pass)
        var quit = lettersSession()
        #expect(quit.decide(type: .keyDown, keyCode: 12, flags: .maskCommand) == .pass, "⌘Q stays the app's")
    }

    @Test func stickySessionsTakeAPlainLetter() {
        var state = EventTapInterceptionState(
            mode: .watching, holdModifier: .maskCommand, persistentShortcut: .optionTab)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskAlternate)
        state.windowShortcutKeyCodes = [Self.keyJ]
        #expect(
            state.decide(type: .keyDown, keyCode: Self.keyJ, flags: [])
                == EventTapDecision(disposition: .consume, input: .windowShortcut(keyCode: Self.keyJ)))
    }

    @Test func lettersNeverWorkOutsideASessionAndNeverOutliveOne() {
        for mode: TapMode in [.watching, .off, .passthrough] {
            var state = EventTapInterceptionState(
                mode: mode, holdModifier: .maskCommand, persistentShortcut: .optionTab,
                windowShortcutKeyCodes: [Self.keyJ])
            #expect(state.decide(type: .keyDown, keyCode: Self.keyJ, flags: .maskCommand) == .pass, "\(mode)")
        }
        var next = lettersSession()
        next.mode = .watching
        _ = next.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
        #expect(next.windowShortcutKeyCodes.isEmpty, "a new session starts without letters")
        var reset = lettersSession()
        reset.reset()
        #expect(reset.windowShortcutKeyCodes.isEmpty)
    }
}

// MARK: - Rapid presses while main is busy

/// Main handles the tap's events in order and can be behind (AltTab 246d2ed6,
/// 59881332): the second of two quick presses was taken as a step of the first
/// session, which had already ended, and did nothing.
struct EventTapRapidPressTests {
    private func press(_ state: inout EventTapInterceptionState) -> SwitcherInputEvent? {
        let input = state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand).input
        _ = state.decide(type: .keyUp, keyCode: KeyCode.tab, flags: .maskCommand)
        return input
    }

    private func release(_ state: inout EventTapInterceptionState) -> SwitcherInputEvent? {
        state.decide(type: .flagsChanged, keyCode: 55, flags: []).input
    }

    @Test func aPressAfterTheReleaseStartsASessionBeforeMainEndedTheFirst() {
        var state = EventTapInterceptionState(mode: .watching)
        #expect(press(&state) == .trigger(backward: false))
        #expect(release(&state) == .modifierReleased)
        #expect(press(&state) == .trigger(backward: false))
    }

    /// What main says about the first session arrives while the second is open.
    @Test func endingTheFirstSessionLateLeavesTheSecondOpen() {
        var state = EventTapInterceptionState(mode: .watching)
        _ = press(&state)
        _ = release(&state)
        _ = press(&state)

        state.sessionWasHeard()
        state.sessionOpened(.sessionHeld)
        state.sessionEnded(isEnabled: true)
        #expect(state.mode == .sessionHeld, "the second press still owns the keys")

        state.sessionWasHeard()
        state.sessionOpened(.sessionHeld)
        #expect(release(&state) == .modifierReleased)
        state.sessionEnded(isEnabled: true)
        #expect(state.mode == .watching)
    }

    /// Main opens the first session only after its release: the tap keeps watching,
    /// so the next press is a new session and not a step.
    @Test func openingAReleasedSessionDoesNotTakeTheKeysBack() {
        var state = EventTapInterceptionState(mode: .watching)
        _ = press(&state)
        _ = release(&state)
        state.sessionWasHeard()
        state.sessionOpened(.sessionHeld)
        #expect(state.mode == .watching)
        #expect(press(&state) == .trigger(backward: false))
    }

    @Test func disablingEndsEverySession() {
        var state = EventTapInterceptionState(mode: .watching)
        _ = press(&state)
        state.sessionEnded(isEnabled: false)
        #expect(state.mode == .off)
    }

    // MARK: - A key that ends the session (#177)

    /// Main is busy, so the tap decides about Escape and the next Tab on its own.
    @Test(arguments: [KeyCode.escape, KeyCode.returnKey])
    func aPressRightAfterTheEndStartsANewSession(_ ending: Int64) {
        var state = EventTapInterceptionState(mode: .watching)
        #expect(press(&state) == .trigger(backward: false))
        _ = state.decide(type: .keyDown, keyCode: ending, flags: .maskCommand)
        #expect(press(&state) == .trigger(backward: false))
        // main gets to the first session only now
        state.sessionWasHeard()
        state.sessionOpened(.sessionHeld)
        state.sessionEnded(isEnabled: true)
        #expect(state.mode == .sessionHeld)
        #expect(release(&state) == .modifierReleased)
    }

    /// The key is still held after it ended the session: the app in front gets none of it.
    @Test func theRestOfAHeldKeyStaysWithWindowHop() {
        var state = EventTapInterceptionState(mode: .watching)
        _ = press(&state)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.returnKey, flags: .maskCommand)
        #expect(state.decide(type: .keyDown, keyCode: KeyCode.returnKey, flags: [], isRepeat: true) == .consume)
        #expect(state.decide(type: .keyUp, keyCode: KeyCode.returnKey, flags: []) == .consume)
        #expect(state.decide(type: .keyDown, keyCode: KeyCode.returnKey, flags: []) == .pass)
    }

    @Test func mainDoesNotReopenASessionThatEscapeEnded() {
        var state = EventTapInterceptionState(mode: .watching)
        _ = press(&state)
        _ = state.decide(type: .keyDown, keyCode: KeyCode.escape, flags: .maskCommand)
        state.sessionWasHeard()
        state.sessionOpened(.sessionHeld)
        #expect(state.mode == .watching)
        #expect(state.decide(type: .keyUp, keyCode: KeyCode.escape, flags: .maskCommand) == .consume)
    }
}
