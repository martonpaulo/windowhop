import AppKit
import ApplicationServices
import Synchronization
import WindowHopKit
import WindowHopSupport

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
    public convenience init() {
        self.init(createTap: Self.createSystemTap)
    }

    /// A test passes its own maker, so it never taps the machine's keyboard.
    init(createTap: @escaping (EventTap) -> CFMachPort?) {
        self.createTap = createTap
    }

    private let createTap: (EventTap) -> CFMachPort?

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
    public func beginAppTabsSession() -> Bool {
        readTypingKeys()
        return tapThreadState.withLock { $0.interception.beginAppTabsSession() }
    }

    /// The letters the shown tiles carry; only main writes it (#139).
    public var windowShortcutKeyCodes: Set<Int64> {
        get { tapThreadState.withLock { $0.interception.windowShortcutKeyCodes } }
        set { tapThreadState.withLock { $0.interception.windowShortcutKeyCodes = newValue } }
    }

    public var windowShortcutModifier: CGEventFlags {
        tapThreadState.withLock { $0.interception.windowShortcutModifier }
    }

    /// See `EventTapInterceptionState.sessionWasHeard`.
    public func sessionWasHeard() {
        readTypingKeys()
        tapThreadState.withLock { $0.interception.sessionWasHeard() }
    }

    /// Reads what each key types on the current keyboard layout (#208): when the tap
    /// starts, so the first session has it, and as each session opens, for a layout the
    /// user changed since. Nothing watches the layout while WindowHop is idle.
    private func readTypingKeys() {
        let keys = KeyboardLayout.current.typingKeys()
        tapThreadState.withLock { $0.interception.typingKeys = keys }
    }

    /// See `EventTapInterceptionState.sessionOpened`.
    public func sessionOpened(_ mode: TapMode) {
        tapThreadState.withLock { $0.interception.sessionOpened(mode) }
    }

    /// See `EventTapInterceptionState.sessionEnded`.
    public func sessionEnded(isEnabled: Bool) {
        tapThreadState.withLock { $0.interception.sessionEnded(isEnabled: isEnabled) }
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
        guard let tap = createTap(self) else {
            Log.store(.eventTapNotCreated)
            return false
        }
        readTypingKeys()
        tapThreadState.withLock { $0.eventTap = TapPort(port: tap) }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(BackgroundWork.eventTapThread.runLoop, source, .commonModes)
        return true
    }

    /// Brings the tap back after an event that can have cost it: a wake, an
    /// unlock, a change of app. A tap that could not be made is made now, and one
    /// that macOS turned off is turned on. Call only while WindowHop intercepts.
    public func restore() {
        let isMissing = tapThreadState.withLock { $0.eventTap == nil }
        if start(), isMissing { mode = .watching }
    }

    private static func createSystemTap(for tap: EventTap) -> CFMachPort? {
        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        // The C callback captures nothing: it reaches the tap through `userInfo`.
        // Unretained is safe because `AppDelegate` owns this instance for the whole
        // process.
        return CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: eventTapCallback,
            userInfo: Unmanaged.passUnretained(tap).toOpaque())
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
                tap: consumed \(inputEvent.logDescription, privacy: .public) \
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

extension EventTap: SwitcherKeys {}
