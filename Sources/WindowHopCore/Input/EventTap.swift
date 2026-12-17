import AppKit
import ApplicationServices
import Synchronization
import WindowHopKit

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

enum EventTapDisposition: Equatable, Sendable {
    case pass
    case consume
}

/// Which shortcut opened the session the tap owns. It decides what `` ` `` does
/// inside the session: the trigger key of a current-app session, the
/// step-back key of an all-windows one (#135, #138).
enum TapSessionKind: Equatable, Sendable {
    case allWindows
    case currentApplication
    /// The tabs list (#192): keys as in a persistent session.
    case applicationTabs
}

struct EventTapDecision: Equatable, Sendable {
    let disposition: EventTapDisposition
    let input: SwitcherInputEvent?

    static let pass = EventTapDecision(disposition: .pass, input: nil)
    static let consume = EventTapDecision(disposition: .consume, input: nil)
}

/// Pure, lock-contained interception state. It owns the complete key sequence:
/// a keyUp remains suppressed even if the main thread already ended the
/// session after its keyDown. That prevents orphaned Tab events from reaching
/// the native switcher during rapid input or cancellation.
struct EventTapInterceptionState: Sendable {
    var mode: TapMode = .off
    var holdModifier: CGEventFlags = .maskCommand
    var persistentShortcut: PersistentShortcut?
    /// The optional current-app trigger; nil when it is Off.
    var currentAppShortcut: CurrentAppShortcut?
    /// The tabs list's chord; nil while the list is off or has none (#192).
    var appTabsShortcut: PersistentShortcut?
    /// The hold modifier of the shortcut that opened the session, set when the
    /// tap consumes a trigger; nil before any did, and then the switcher's.
    private(set) var openedHoldModifier: CGEventFlags?
    private(set) var sessionKind: TapSessionKind = .allWindows

    /// The modifier whose release ends the held session: the hold modifier of
    /// the shortcut that opened it, so a ⌥` session never releases on ⌘.
    var sessionHoldModifier: CGEventFlags { openedHoldModifier ?? holdModifier }
    /// The letter keys the shown tiles carry (#139). Main sets it when the panel
    /// is revealed and on each reconciliation; it is empty before the reveal,
    /// so letters pass through until the tiles show them.
    var windowShortcutKeyCodes: Set<Int64> = []
    /// True while the Settings shortcut recorder is recording. Owned by the
    /// recorder, not the tap lifecycle, so `reset()` keeps it: while it is set,
    /// `watching` passes every key so an already-active chord reaches the
    /// recorder instead of opening a session. Fail-safe if it were stuck: only
    /// WindowHop's own chords pause, native Cmd-Tab keeps working.
    var isRecordingShortcut = false
    private(set) var suppressedKeyUps: Set<Int64> = []

    mutating func reset() {
        mode = .off
        suppressedKeyUps.removeAll()
        openedHoldModifier = nil
        sessionKind = .allWindows
        windowShortcutKeyCodes.removeAll()
    }

    mutating func decide(
        type: CGEventType,
        keyCode: Int64,
        flags: CGEventFlags,
        isRepeat: Bool = false
    ) -> EventTapDecision {
        if type == .flagsChanged {
            guard mode == .sessionHeld, !flags.contains(sessionHoldModifier) else {
                return .pass
            }
            return EventTapDecision(disposition: .pass, input: .modifierReleased)
        }

        // A key-up is consumed only when the latest key-down of that key was. Each
        // key-down drops the key's ownership here and the branches below take it again
        // only when they consume this key-down. So a key-up missed while the tap was
        // disabled (timeout, user input, sleep) heals at the next press of that key,
        // without a timer and without a reset that would leak a held session's Tab
        // release after the re-enable.
        if type == .keyDown {
            suppressedKeyUps.remove(keyCode)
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
            } else {
                return .pass
            }
            if type == .keyDown {
                suppressedKeyUps.insert(keyCode)
                return EventTapDecision(disposition: .consume, input: input)
            }
            return type == .keyUp ? .consume : .pass
        }
    }

    private mutating func beginSession(
        _ newMode: TapMode, kind: TapSessionKind, holdModifier modifier: CGEventFlags, keyCode: Int64
    ) {
        mode = newMode
        sessionKind = kind
        openedHoldModifier = modifier
        // a new session never inherits the previous one's letters
        windowShortcutKeyCodes.removeAll()
        suppressedKeyUps.insert(keyCode)
    }

    /// Starts the tabs list's session once main has its tabs, unless another
    /// session started or the tap stopped watching in the meantime.
    mutating func beginAppTabsSession() -> Bool {
        guard mode == .watching else { return false }
        mode = .sessionSticky
        sessionKind = .applicationTabs
        openedHoldModifier = nil
        windowShortcutKeyCodes.removeAll()
        return true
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
    /// Caps Lock, Fn and the keypad flag are ignored. Two exceptions: the
    /// switcher trigger keeps stepping in any session, and ⌘, needs ⌘.
    private func sessionEvent(
        for keyCode: Int64,
        flags: CGEventFlags,
        sticky: Bool,
        isRepeat: Bool
    ) -> SwitcherInputEvent? {
        let opener = sessionKind == .applicationTabs ? appTabsShortcut : persistentShortcut
        let owner = sticky ? opener?.modifiers ?? [] : sessionHoldModifier
        let foreign = flags.intersection(Self.chordModifiers).subtracting(owner)
        if keyCode == KeyCode.comma {
            return flags.contains(.maskCommand) && foreign.subtracting(.maskCommand).isEmpty
                ? .openSettings : nil
        }
        if keyCode == KeyCode.tab, isSwitcherTrigger(keyCode: keyCode, flags: flags) {
            return .step(backward: flags.contains(.maskShift), isRepeat: isRepeat)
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
            return windowShortcutKeyCodes.contains(keyCode) ? .windowShortcut(keyCode: keyCode) : nil
        }
    }

    /// The modifiers that make a chord belong to someone; Shift never does.
    private static let chordModifiers: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl]

    private func otherModifiers(than holdModifier: CGEventFlags) -> CGEventFlags {
        Self.chordModifiers.subtracting(holdModifier)
    }
}

/// A consuming CGEvent tap. AltTab disables the native Cmd-Tab symbolic hotkey with
/// the private CGSSetSymbolicHotKeyEnabled and restores it on quit; WindowHop instead
/// consumes the chord in the tap. That is inherently fail-safe: if WindowHop is
/// disabled, quits, crashes, loses permission, or the tap is silenced by Secure Input,
/// events flow again and the native macOS switcher is untouched.
@MainActor
public final class EventTap {

    /// Everything the tap thread touches, behind one lock: the interception state
    /// the callback decides with, and the port it re-enables after a timeout.
    private struct TapThreadState {
        var interception = EventTapInterceptionState()
        var eventTap: TapPort?
    }

    /// The tap's mach port, shared between main (start/stop/re-arm) and the tap
    /// thread (re-enable after a timeout).
    ///
    /// `@unchecked Sendable` invariant: the port is an immutable CF reference whose
    /// retain/release is atomic, and `CGEvent.tapEnable`/`tapIsEnabled` are safe to
    /// call from any thread (the tap thread re-enables it by design); the mutable
    /// slot holding it is guarded by `tapThreadState`'s mutex.
    private struct TapPort: @unchecked Sendable {
        let port: CFMachPort
    }

    private nonisolated let tapThreadState = Mutex(TapThreadState())
    /// The run-loop source only main touches (start/stop).
    private var runLoopSource: CFRunLoopSource?

    /// Called on the main queue with each semantic event.
    public var onEvent: ((SwitcherInputEvent) -> Void)?

    /// Owned by `AppDelegate` for the whole process, which is what makes the
    /// unretained `userInfo` pointer the C callback receives sound.
    public init() {}

    public var mode: TapMode {
        get { tapThreadState.withLock { $0.interception.mode } }
        set { tapThreadState.withLock { $0.interception.mode = newValue } }
    }

    public var holdModifier: CGEventFlags {
        get { tapThreadState.withLock { $0.interception.holdModifier } }
        set { tapThreadState.withLock { $0.interception.holdModifier = newValue } }
    }

    /// The optional "Open WindowHop" chord; nil when unassigned.
    public var persistentShortcut: PersistentShortcut? {
        get { tapThreadState.withLock { $0.interception.persistentShortcut } }
        set { tapThreadState.withLock { $0.interception.persistentShortcut = newValue } }
    }

    /// The optional current-app trigger; nil when it is Off.
    public var currentAppShortcut: CurrentAppShortcut? {
        get { tapThreadState.withLock { $0.interception.currentAppShortcut } }
        set { tapThreadState.withLock { $0.interception.currentAppShortcut = newValue } }
    }

    /// The tabs list's chord; nil while the list is off or has none (#192).
    public var appTabsShortcut: PersistentShortcut? {
        get { tapThreadState.withLock { $0.interception.appTabsShortcut } }
        set { tapThreadState.withLock { $0.interception.appTabsShortcut = newValue } }
    }

    /// See `EventTapInterceptionState.beginAppTabsSession`.
    func beginAppTabsSession() -> Bool {
        tapThreadState.withLock { $0.interception.beginAppTabsSession() }
    }

    /// The letters the shown tiles carry; only main writes it (#139).
    public var windowShortcutKeyCodes: Set<Int64> {
        get { tapThreadState.withLock { $0.interception.windowShortcutKeyCodes } }
        set { tapThreadState.withLock { $0.interception.windowShortcutKeyCodes = newValue } }
    }

    /// The modifier whose release ends the current held session; the tap is
    /// its only owner.
    public var sessionHoldModifier: CGEventFlags {
        tapThreadState.withLock { $0.interception.sessionHoldModifier }
    }

    /// Set while the Settings shortcut recorder is recording; see
    /// `EventTapInterceptionState.isRecordingShortcut`. `stop()` keeps it.
    public var isRecordingShortcut: Bool {
        get { tapThreadState.withLock { $0.interception.isRecordingShortcut } }
        set { tapThreadState.withLock { $0.interception.isRecordingShortcut = newValue } }
    }

    /// Creates the tap on the dedicated tap thread. Returns false when tap creation
    /// fails (no Accessibility permission).
    @discardableResult
    public func start() -> Bool {
        if tapThreadState.withLock({ $0.eventTap != nil }) {
            reEnableIfNeeded()
            return true
        }
        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        // The C callback captures nothing: it reaches the tap through `userInfo`.
        // Unretained is safe because `AppDelegate` owns this instance for the whole
        // process.
        guard
            let tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: eventTapCallback,
                userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        tapThreadState.withLock { $0.eventTap = TapPort(port: tap) }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(BackgroundWork.eventTapThread.runLoop, source, .commonModes)
        return true
    }

    public func stop() {
        let eventTap = tapThreadState.withLock { state in
            defer {
                state.eventTap = nil
                state.interception.reset()
            }
            return state.eventTap
        }
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap.port, enable: false)
            if let runLoopSource {
                CFRunLoopRemoveSource(BackgroundWork.eventTapThread.runLoop, runLoopSource, .commonModes)
            }
        }
        runLoopSource = nil
    }

    /// macOS silently disables taps after sleep/wake or long stalls without sending
    /// tapDisabled events; callers re-arm on wake and unlock notifications.
    public func reEnableIfNeeded() {
        guard let eventTap = tapThreadState.withLock({ $0.eventTap?.port }),
            !CGEvent.tapIsEnabled(tap: eventTap)
        else { return }
        CGEvent.tapEnable(tap: eventTap, enable: true)
        Log.store(.eventTapTurnedOnAgain(.foundOff))
    }

    // MARK: - Callback (runs on the tap thread; must stay small and non-blocking)

    /// Both disable notices re-enable the tap. The interception state is kept on
    /// purpose: a held session stays owned, and a key-up missed while the tap was
    /// off heals at the next key-down of that key (`EventTapInterceptionState.decide`).
    nonisolated static func tapStop(_ type: CGEventType) -> Log.EventTapStop? {
        switch type {
        case .tapDisabledByTimeout: .timeout
        case .tapDisabledByUserInput: .userInput
        default: nil
        }
    }

    fileprivate nonisolated func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if let stop = Self.tapStop(type) {
            if let eventTap = tapThreadState.withLock({ $0.eventTap?.port }) {
                CGEvent.tapEnable(tap: eventTap, enable: true)
                // the callback only decides and posts; main writes the message
                DispatchQueue.main.async { Log.store(.eventTapTurnedOnAgain(stop)) }
            }
            return Unmanaged.passUnretained(event)
        }
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        let decision = tapThreadState.withLock {
            $0.interception.decide(type: type, keyCode: keyCode, flags: flags, isRepeat: isRepeat)
        }
        if let input = decision.input {
            post(input)
        }
        return decision.disposition == .consume
            ? nil
            : Unmanaged.passUnretained(event)
    }

    private nonisolated func post(_ inputEvent: SwitcherInputEvent) {
        let postedAt = CFAbsoluteTimeGetCurrent()
        DispatchQueue.main.async { [weak self] in
            // Logged here on main, not in `handle`: the tap callback only decides and posts.
            let hopMs = (CFAbsoluteTimeGetCurrent() - postedAt) * 1000
            Log.input.debug(
                """
                tap: consumed \(String(describing: inputEvent), privacy: .public) \
                (+\(hopMs, format: .fixed(precision: 2), privacy: .public)ms hop)
                """)
            self?.onEvent?(inputEvent)
        }
    }
}

/// The tap's C callback runs on the event-tap thread. It is a file-scope constant, not a
/// closure written inside the `@MainActor` class: Swift 6 would give such a closure the
/// class's isolation and trap on the tap thread at the first key event.
let eventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    return Unmanaged<EventTap>.fromOpaque(userInfo).takeUnretainedValue()
        .handle(type: type, event: event)
}
