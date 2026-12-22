#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// Semantic input events the tap produces for the controller (delivered on main).
public enum SwitcherInputEvent: Equatable, Sendable {
    case trigger(backward: Bool)
    /// The current-app shortcut: a held session of the frontmost app's windows (#138).
    case triggerCurrentApp(backward: Bool)
    case openPersistent
    /// The tabs list's shortcut (#192). The tap keeps watching: main reads the
    /// tabs first and then starts the session (`EventTap.beginAppTabsSession`).
    case openAppTabs
    /// `isRepeat`: macOS sent the key-down again because the key is held (#195).
    case step(backward: Bool, isRepeat: Bool)
    case modifierReleased
    case escape
    case returnKey
    case spaceKey
    case arrow(SwitcherState.ArrowDirection)
    case deleteKey
    case openSettings
    /// A tile's letter (#139). The controller resolves the key code against its
    /// own assignment on main, so a reconciliation between the tap's decision
    /// and main can never activate the wrong window.
    case windowShortcut(keyCode: Int64)
    /// The text typed so far, after each letter, Delete or Escape that changed it (#208).
    case search(WindowSearch)

    /// The event as the log may show it: never what was typed.
    public var logDescription: String {
        if case .search = self { return "search" }
        return String(describing: self)
    }

    /// The keys that always end an open session. The tap ends it with them at once,
    /// as with the release: a Tab pressed right after Escape, while main is busy,
    /// starts a new session and is not lost as a step of the old one (#177).
    var endsTheSession: Bool {
        switch self {
        case .escape, .returnKey, .spaceKey, .openSettings: true
        default: false
        }
    }
}

/// What the tap callback is allowed to consume right now. Kept in a tiny
/// mutex-protected box because the callback must decide synchronously on its own thread.
public enum TapMode: Equatable, Sendable {
    /// switcher disabled or permission missing: consume nothing, native Cmd-Tab works
    case off
    /// idle: consume only the two configured trigger chords
    case watching
    /// hold-based session: consume the handled keys; modifier release ends it
    case sessionHeld
    /// persistent session: like sessionHeld, but modifier release is meaningless
    /// and Space also activates
    case sessionSticky
    /// close-confirmation dialog open: consume nothing so the dialog gets the keyboard
    case passthrough
}

public enum EventTapDisposition: Equatable, Sendable {
    case pass
    case consume
}

/// Which shortcut opened the session the tap owns. It decides what `` ` `` does
/// inside the session: the trigger key of a current-app session, the
/// step-back key of an all-windows one (#135, #138).
public enum TapSessionKind: Equatable, Sendable {
    case allWindows
    case currentApplication
    /// The tabs list (#192): keys as in a persistent session.
    case applicationTabs
}

public struct EventTapDecision: Equatable, Sendable {
    public let disposition: EventTapDisposition
    public let input: SwitcherInputEvent?

    public static let pass = EventTapDecision(disposition: .pass, input: nil)
    public static let consume = EventTapDecision(disposition: .consume, input: nil)
}

/// Pure, lock-contained interception state. It owns the complete key sequence:
/// a keyUp remains suppressed even if the main thread already ended the
/// session after its keyDown. That prevents orphaned Tab events from reaching
/// the native switcher during rapid input or cancellation.
public struct EventTapInterceptionState: Sendable {
    public var mode: TapMode = .off
    public var holdModifier: CGEventFlags = .maskCommand
    public var persistentShortcut: PersistentShortcut?
    /// The optional current-app trigger; nil when it is Off.
    public var currentAppShortcut: CurrentAppShortcut?
    /// The tabs list's chord; nil while the list is off or has none (#192).
    public var appTabsShortcut: PersistentShortcut?
    /// The hold modifier of the shortcut that opened the session, set when the
    /// tap consumes a trigger; nil before any did, and then the switcher's.
    public private(set) var openedHoldModifier: CGEventFlags?
    public private(set) var sessionKind: TapSessionKind = .allWindows

    /// The modifier whose release ends the held session: the hold modifier of
    /// the shortcut that opened it, so a ⌥` session never releases on ⌘.
    public var sessionHoldModifier: CGEventFlags { openedHoldModifier ?? holdModifier }
    /// Sessions this state started that main has not heard of yet. Main works
    /// through the events in order, so on a busy Mac it can still be ending one
    /// session when the next one has started here; what it then says about the old
    /// one must not touch the new one.
    private var unheardSessions = 0
    /// True from the key that ended a session here until main ends it too.
    private var sessionEndedHere = false

    /// The letter keys the shown tiles carry (#139). Main sets it when the panel
    /// is revealed and on each reconciliation; it is empty before the reveal,
    /// so ⌥ and a letter picks nothing until the tiles show their letters.
    public var windowShortcutKeyCodes: Set<Int64> = []
    /// The modifier that makes a letter pick its tile, because a letter alone types
    /// (#208). It is Option, or Command in a session held with Option or Control: there
    /// Option is already down, or ⌃⌥ belongs to VoiceOver. Fixed for the whole session.
    public private(set) var windowShortcutModifier: CGEventFlags = .maskAlternate
    /// What each key types; main reads it from the keyboard layout (`TypingKey.table`).
    /// Like `isRecordingShortcut`, it is not part of a session, so `reset()` keeps it.
    public var typingKeys: [Int64: TypingKey] = [:]
    /// The text typed in this session. It is kept here because it decides, before main
    /// hears of the key, whether Escape and Delete belong to the text.
    private var search = WindowSearch()
    /// True while the Settings shortcut recorder is recording. Owned by the
    /// recorder, not the tap lifecycle, so `reset()` keeps it: while it is set,
    /// `watching` passes every key so an already-active chord reaches the
    /// recorder instead of opening a session. Fail-safe if it were stuck: only
    /// WindowHop's own chords pause, native Cmd-Tab keeps working.
    public var isRecordingShortcut = false
    public private(set) var suppressedKeyUps: Set<Int64> = []

    public init(
        mode: TapMode = .off, holdModifier: CGEventFlags = .maskCommand,
        persistentShortcut: PersistentShortcut? = nil, currentAppShortcut: CurrentAppShortcut? = nil,
        appTabsShortcut: PersistentShortcut? = nil, windowShortcutKeyCodes: Set<Int64> = [],
        isRecordingShortcut: Bool = false
    ) {
        self.mode = mode
        self.holdModifier = holdModifier
        self.persistentShortcut = persistentShortcut
        self.currentAppShortcut = currentAppShortcut
        self.appTabsShortcut = appTabsShortcut
        self.windowShortcutKeyCodes = windowShortcutKeyCodes
        self.isRecordingShortcut = isRecordingShortcut
    }

    public mutating func reset() {
        mode = .off
        suppressedKeyUps.removeAll()
        openedHoldModifier = nil
        sessionKind = .allWindows
        clearSessionKeys()
        unheardSessions = 0
        sessionEndedHere = false
    }

    /// Main has received the event that started a session.
    public mutating func sessionWasHeard() {
        unheardSessions = max(0, unheardSessions - 1)
    }

    /// Main shows the session it heard of last. A session that was released, or
    /// replaced by a newer one, meanwhile keeps the mode it has here.
    public mutating func sessionOpened(_ newMode: TapMode) {
        guard unheardSessions == 0, !sessionEndedHere else { return }
        mode = newMode
    }

    /// Main ended a session, or had nothing to show for it. `isEnabled` is whether
    /// WindowHop still intercepts at all.
    public mutating func sessionEnded(isEnabled: Bool) {
        guard !isEnabled || unheardSessions == 0 else { return }
        sessionEndedHere = false
        clearSessionKeys()
        mode = isEnabled ? .watching : .off
    }

    /// A new session never inherits the previous one's letters or text.
    private mutating func clearSessionKeys() {
        windowShortcutKeyCodes.removeAll()
        search = WindowSearch()
    }

    public mutating func decide(
        type: CGEventType,
        keyCode: Int64,
        flags: CGEventFlags,
        isRepeat: Bool = false
    ) -> EventTapDecision {
        if type == .flagsChanged {
            guard mode == .sessionHeld, !flags.contains(sessionHoldModifier) else {
                return .pass
            }
            // ended here at once: a press that arrives before main has ended the
            // session starts a new one, and was lost as a step of the old one
            mode = .watching
            sessionEndedHere = true
            return EventTapDecision(disposition: .pass, input: .modifierReleased)
        }

        // A key-up is consumed only when the latest key-down of that key was. Each
        // key-down drops the key's ownership here and the branches below take it again
        // only when they consume this key-down. So a key-up missed while the tap was
        // disabled (timeout, user input, sleep) heals at the next press of that key,
        // without a timer and without a reset that would leak a held session's Tab
        // release after the re-enable.
        if type == .keyDown, suppressedKeyUps.remove(keyCode) != nil, isRepeat, mode == .watching {
            // the key that ended the session is still held: no app gets the rest of it
            suppressedKeyUps.insert(keyCode)
            return .consume
        }

        // Consume the matching release even when the controller moved back to
        // watching between the down/up halves of a rapid chord.
        if type == .keyUp, suppressedKeyUps.remove(keyCode) != nil {
            return .consume
        }

        switch mode {
        case .off, .passthrough:
            return .pass
        case .watching:
            guard type == .keyDown, !isRecordingShortcut else { return .pass }
            if isSwitcherTrigger(keyCode: keyCode, flags: flags) {
                beginSession(.sessionHeld, kind: .allWindows, holdModifier: holdModifier, keyCode: keyCode)
                return EventTapDecision(
                    disposition: .consume,
                    input: .trigger(backward: flags.contains(.maskShift)))
            }
            if let persistentShortcut,
                persistentShortcut.matches(keyCode: keyCode, flags: flags)
            {
                beginSession(.sessionSticky, kind: .allWindows, holdModifier: holdModifier, keyCode: keyCode)
                return EventTapDecision(disposition: .consume, input: .openPersistent)
            }
            if let currentAppShortcut, isCurrentAppTrigger(keyCode: keyCode, flags: flags) {
                beginSession(
                    .sessionHeld, kind: .currentApplication,
                    holdModifier: currentAppShortcut.holdModifier, keyCode: keyCode)
                return EventTapDecision(
                    disposition: .consume,
                    input: .triggerCurrentApp(backward: flags.contains(.maskShift)))
            }
            // last, so the list never takes a chord from a switcher shortcut
            if let appTabsShortcut, appTabsShortcut.matches(keyCode: keyCode, flags: flags) {
                suppressedKeyUps.insert(keyCode)
                return EventTapDecision(disposition: .consume, input: .openAppTabs)
            }
            return .pass
        case .sessionHeld, .sessionSticky:
            let sticky = mode == .sessionSticky
            if persistentShortcut?.matches(keyCode: keyCode, flags: flags) == true
                || appTabsShortcut?.matches(keyCode: keyCode, flags: flags) == true
            {
                if type == .keyDown { suppressedKeyUps.insert(keyCode) }
                return .consume
            }
            // the current-app trigger keeps stepping in its own session, even
            // with the sticky owner modifiers, like Tab in the switcher's
            let input: SwitcherInputEvent
            if sessionKind == .currentApplication, isCurrentAppTrigger(keyCode: keyCode, flags: flags) {
                input = .step(backward: flags.contains(.maskShift), isRepeat: isRepeat)
            } else if let event = sessionEvent(for: keyCode, flags: flags, sticky: sticky, isRepeat: isRepeat) {
                input = event
            } else if isForeignCurrentAppChord(keyCode: keyCode, flags: flags) {
                // WindowHop's own chord never leaks to the app, and never
                // changes the scope of an open session
                if type == .keyDown { suppressedKeyUps.insert(keyCode) }
                return .consume
            } else if type == .keyDown, let typed = typedText(for: keyCode, flags: flags, sticky: sticky) {
                suppressedKeyUps.insert(keyCode)
                search.type(typed)
                return typed.isEmpty ? .consume : EventTapDecision(disposition: .consume, input: .search(search))
            } else {
                return .pass
            }
            if type == .keyDown { return takeKeyDown(keyCode, as: input, isRepeat: isRepeat) }
            return type == .keyUp ? .consume : .pass
        }
    }

    private mutating func takeKeyDown(
        _ keyCode: Int64, as input: SwitcherInputEvent, isRepeat: Bool
    ) -> EventTapDecision {
        suppressedKeyUps.insert(keyCode)
        if input == .deleteKey, search.text.isEmpty, isRepeat {
            // held until the text was gone: it must not go on and close a window
            return .consume
        }
        if editsSearch(input) { return EventTapDecision(disposition: .consume, input: .search(search)) }
        if input.endsTheSession {
            mode = .watching
            sessionEndedHere = true
        }
        return EventTapDecision(disposition: .consume, input: input)
    }

    private mutating func beginSession(
        _ newMode: TapMode, kind: TapSessionKind, holdModifier modifier: CGEventFlags, keyCode: Int64
    ) {
        mode = newMode
        unheardSessions += 1
        sessionEndedHere = false
        sessionKind = kind
        openedHoldModifier = modifier
        windowShortcutModifier = newMode == .sessionHeld && modifier != .maskCommand ? .maskCommand : .maskAlternate
        clearSessionKeys()
        suppressedKeyUps.insert(keyCode)
    }

    /// Starts the tabs list's session once main has its tabs, unless another
    /// session started or the tap stopped watching in the meantime.
    public mutating func beginAppTabsSession() -> Bool {
        guard mode == .watching else { return false }
        mode = .sessionSticky
        sessionKind = .applicationTabs
        openedHoldModifier = nil
        windowShortcutModifier = .maskAlternate
        clearSessionKeys()
        return true
    }

    /// Whether a session key belongs to the typed text instead, which it then changes:
    /// Escape clears it, Delete takes the last letter, and Space is part of it.
    private mutating func editsSearch(_ input: SwitcherInputEvent) -> Bool {
        switch input {
        case .escape: return search.clear()
        case .deleteKey: return search.deleteLast()
        case .spaceKey where !search.text.isEmpty:
            search.type(" ")
            return true
        default: return false
        }
    }

    /// What a key with no other meaning in the session types: empty for a key that is
    /// taken and types nothing, nil for a key that is not WindowHop's.
    private func typedText(for keyCode: Int64, flags: CGEventFlags, sticky: Bool) -> String? {
        guard let key = typingKeys[keyCode] else { return nil }
        let foreign = foreignModifiers(in: flags, sticky: sticky)
        if flags.contains(windowShortcutModifier), foreign.subtracting(windowShortcutModifier).isEmpty {
            // a letter that no tile carries: the app behind must not type ⌥Q's «œ»
            return ""
        }
        guard foreign.isEmpty else { return nil }
        return key.text(shift: flags.contains(.maskShift), command: flags.contains(.maskCommand))
    }

    /// The ⌘, ⌥ and ⌃ held that do not own the session: the hold modifier owns a held
    /// one, the modifiers of the chord that opened it a sticky one.
    private func foreignModifiers(in flags: CGEventFlags, sticky: Bool) -> CGEventFlags {
        let opener = sessionKind == .applicationTabs ? appTabsShortcut : persistentShortcut
        let owner = sticky ? opener?.modifiers ?? [] : sessionHoldModifier
        return flags.intersection(Self.chordModifiers).subtracting(owner)
    }

    private func isCurrentAppTrigger(keyCode: Int64, flags: CGEventFlags) -> Bool {
        guard let currentAppShortcut, keyCode == KeyCode.grave else { return false }
        let modifier = currentAppShortcut.holdModifier
        return flags.contains(modifier) && flags.isDisjoint(with: otherModifiers(than: modifier))
    }

    /// The current-app chord pressed inside a session it did not open, with
    /// whatever else is held (⌥` while ⌘Tab is held).
    private func isForeignCurrentAppChord(keyCode: Int64, flags: CGEventFlags) -> Bool {
        guard sessionKind != .currentApplication, let currentAppShortcut, keyCode == KeyCode.grave else {
            return false
        }
        return flags.contains(currentAppShortcut.holdModifier)
    }

    private func isSwitcherTrigger(keyCode: Int64, flags: CGEventFlags) -> Bool {
        keyCode == KeyCode.tab
            && flags.contains(holdModifier)
            && flags.isDisjoint(with: otherModifiers(than: holdModifier))
    }

    /// Session keys match only with Shift plus the modifiers that own the
    /// session: the hold modifier in a held session, the Open WindowHop chord's
    /// modifiers in a sticky one. Any other ⌘/⌥/⌃ makes the chord someone
    /// else's, so it passes: ⌃⌥ + arrows/Space/Return/Delete are VoiceOver
    /// commands, and which session tap sees them first depends on which was
    /// created last (`headInsertEventTap`), so matching cannot rely on order.
    /// Caps Lock, Fn and the keypad flag are ignored. Three exceptions: the
    /// switcher trigger keeps stepping in any session, ⌘, needs ⌘, and a tile's
    /// letter needs `windowShortcutModifier`. A key with no meaning here types
    /// (`typedText`).
    private func sessionEvent(
        for keyCode: Int64,
        flags: CGEventFlags,
        sticky: Bool,
        isRepeat: Bool
    ) -> SwitcherInputEvent? {
        let foreign = foreignModifiers(in: flags, sticky: sticky)
        if keyCode == KeyCode.comma, flags.contains(.maskCommand) {
            return foreign.subtracting(.maskCommand).isEmpty ? .openSettings : nil
        }
        if keyCode == KeyCode.tab, isSwitcherTrigger(keyCode: keyCode, flags: flags) {
            return .step(backward: flags.contains(.maskShift), isRepeat: isRepeat)
        }
        if flags.contains(windowShortcutModifier), foreign.subtracting(windowShortcutModifier).isEmpty,
            windowShortcutKeyCodes.contains(keyCode)
        {
            return .windowShortcut(keyCode: keyCode)
        }
        guard foreign.isEmpty else { return nil }
        switch keyCode {
        case KeyCode.tab:
            return .step(backward: flags.contains(.maskShift), isRepeat: isRepeat)
        case KeyCode.escape:
            return .escape
        case KeyCode.returnKey, KeyCode.keypadEnter:
            return .returnKey
        case KeyCode.space where sticky:
            return .spaceKey
        case KeyCode.upArrow:
            return .arrow(.up)
        case KeyCode.downArrow:
            return .arrow(.down)
        case KeyCode.leftArrow:
            return .arrow(.left)
        case KeyCode.rightArrow:
            return .arrow(.right)
        case KeyCode.delete, KeyCode.forwardDelete:
            return .deleteKey
        // native ⌘Tab steps back with ⌘` (#135); in a current-app session `
        // is the trigger key, forward and ⇧` back, like native ⌘` (#138)
        case KeyCode.grave:
            return .step(
                backward: sessionKind != .currentApplication || flags.contains(.maskShift), isRepeat: isRepeat)
        default:
            return nil
        }
    }

    /// The modifiers that make a chord belong to someone; Shift never does.
    private static let chordModifiers: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl]

    private func otherModifiers(than holdModifier: CGEventFlags) -> CGEventFlags {
        Self.chordModifiers.subtracting(holdModifier)
    }
}
