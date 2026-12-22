import Foundation

/// Pure session state machine: semantic keyboard/mouse events in, UI commands out.
/// Runs on the main thread and knows nothing about AX or AppKit.
///
/// Phases:
/// - inactive:   no session
/// - held:       the hold-modifier is down; releasing it activates the selection
/// - sticky:     session continues after a close-confirmation dialog; the modifier is
///               no longer the anchor, so only Return/Escape/click end the session
/// - confirming: a close-confirmation dialog is open; keyboard events pass through to it
public struct SwitcherState: Sendable {
    public enum Phase: Equatable, Sendable {
        case inactive
        case held
        case sticky
        case confirming
    }

    public enum Command: Equatable, Sendable {
        case none
        case show(selectedIndex: Int)
        case select(index: Int)
        case activate(index: Int)
        case cancel
        case requestClose(index: Int)
    }

    public private(set) var phase: Phase = .inactive
    public private(set) var selectedIndex = 0
    public private(set) var itemCount = 0
    /// Grid geometry (set by the panel after layout): items wrap into rows,
    /// so ↑/↓ move by one row while ⇥ and ←/→ stay linear.
    public private(set) var columns = 1
    /// Identity of the current (or most recent) session. It changes each time a
    /// session starts, so work deferred past a teardown — a queued or modal close
    /// confirmation — can tell that the session which asked for it is gone.
    public private(set) var sessionID: UInt64 = 0
    /// Which windows the open session lists. Set only when a session opens and
    /// back to all windows when it ends, so every snapshot taken during the
    /// session (reconciliation included) uses the same scope (#138).
    public private(set) var scope: SwitcherScope = .allWindows

    public init() {}

    public var isActive: Bool { phase != .inactive }

    /// First trigger opens the switcher selecting the previously focused window
    /// (index 1 in MRU order); a backward trigger starts from the end. Further
    /// triggers step the selection and keep the session's scope.
    public mutating func trigger(
        backward: Bool, itemCount count: Int, scope newScope: SwitcherScope = .allWindows
    ) -> Command {
        switch phase {
        case .inactive:
            guard count > 0 else { return .none }
            itemCount = count
            scope = newScope
            phase = .held
            sessionID &+= 1
            selectedIndex = backward ? count - 1 : min(1, count - 1)
            return .show(selectedIndex: selectedIndex)
        case .held, .sticky:
            return step(backward: backward)
        case .confirming:
            return .none
        }
    }

    /// The "Open WindowHop" shortcut: opens a session that survives modifier release.
    /// Selection starts on the previously focused window, like a normal trigger.
    /// Invoking it while a session is already open keeps the current session as-is.
    /// The tabs list (#192) opens the same way, with its own scope and start.
    public mutating func openPersistent(
        itemCount count: Int, scope newScope: SwitcherScope = .allWindows, selecting initialIndex: Int = 1
    ) -> Command {
        guard phase == .inactive else { return .none }
        guard count > 0 else { return .none }
        itemCount = count
        scope = newScope
        phase = .sticky
        sessionID &+= 1
        selectedIndex = max(0, min(initialIndex, count - 1))
        return .show(selectedIndex: selectedIndex)
    }

    /// Space activates the selection, but only in a persistent session; during a
    /// held session Space is not a WindowHop key (⌘Space must stay Spotlight's).
    public mutating func spaceKey() -> Command {
        guard phase == .sticky else { return .none }
        return finish(chosen)
    }

    /// A new press wraps at both ends. A repeat of a key that is held down
    /// (`isRepeat`) stops there instead, like native ⌘Tab, so holding Tab runs to the
    /// end of the list and never past it (#195).
    public mutating func step(backward: Bool, isRepeat: Bool = false) -> Command {
        guard phase == .held || phase == .sticky, itemCount > 0 else { return .none }
        if isRepeat, selectedIndex == (backward ? 0 : itemCount - 1) { return .none }
        selectedIndex =
            backward
            ? (selectedIndex - 1 + itemCount) % itemCount
            : (selectedIndex + 1) % itemCount
        return .select(index: selectedIndex)
    }

    /// Releasing the last held modifier key activates the selection, but only while held.
    public mutating func modifierReleased() -> Command {
        guard phase == .held else { return .none }
        return finish(chosen)
    }

    public mutating func escape() -> Command {
        guard phase == .held || phase == .sticky else { return .none }
        return finish(.cancel)
    }

    public mutating func returnKey() -> Command {
        guard phase == .held || phase == .sticky else { return .none }
        return finish(chosen)
    }

    /// The selected item, or nothing while the search finds none (#208).
    private var chosen: Command { itemCount > 0 ? .activate(index: selectedIndex) : .cancel }

    public enum ArrowDirection: Equatable, Sendable {
        case up, down, left, right
    }

    public mutating func updateColumns(_ value: Int) {
        columns = max(1, value)
    }

    /// ←/→ step linearly with wrap-around; in a multi-row grid ↑/↓ move by one
    /// row (clamped — no vertical wrap, matching spatial expectations). With a
    /// single row ↑/↓ behave like ←/→.
    public mutating func arrow(_ direction: ArrowDirection) -> Command {
        switch direction {
        case .right: return step(backward: false)
        case .left: return step(backward: true)
        case .up:
            guard columns > 1 else { return step(backward: true) }
            return moveSelection(to: selectedIndex - columns)
        case .down:
            guard columns > 1 else { return step(backward: false) }
            return moveSelection(to: selectedIndex + columns)
        }
    }

    private mutating func moveSelection(to index: Int) -> Command {
        guard phase == .held || phase == .sticky,
            index >= 0, index < itemCount
        else { return .none }
        selectedIndex = index
        return .select(index: index)
    }

    public mutating func deleteKey() -> Command {
        closeRequested(index: selectedIndex)
    }

    /// Close request for an explicit item (the hover close control); Delete is the
    /// same flow aimed at the current selection. The selection is left untouched so
    /// a cancelled confirmation restores exactly the previous state.
    public mutating func closeRequested(index: Int) -> Command {
        guard phase == .held || phase == .sticky, scope.allowsClosing,
            index >= 0, index < itemCount
        else { return .none }
        phase = .confirming
        return .requestClose(index: index)
    }

    /// The close-confirmation dialog was dismissed (either way); the session continues
    /// without a held modifier. List changes caused by the close arrive via listChanged.
    public mutating func confirmationFinished() -> Command {
        guard phase == .confirming else { return .none }
        phase = .sticky
        return .none
    }

    /// Whether the close confirmation requested by session `id` is still the one
    /// pending. Deferred and post-modal confirmation work runs only while this holds,
    /// so a teardown (or a newer session) can never be revived by a stale callback.
    public func isConfirming(sessionID id: UInt64) -> Bool {
        phase == .confirming && sessionID == id
    }

    public mutating func itemClicked(index: Int) -> Command {
        guard isActive, index >= 0, index < itemCount else { return .none }
        selectedIndex = index
        return finish(.activate(index: index))
    }

    /// A tile's letter was pressed (#139): select that tile and activate it,
    /// in a held or a sticky session, never while a close confirmation is up.
    public mutating func shortcutPressed(index: Int) -> Command {
        guard phase == .held || phase == .sticky, index >= 0, index < itemCount else { return .none }
        selectedIndex = index
        return finish(.activate(index: index))
    }

    public mutating func outsideClick() -> Command {
        guard phase == .held || phase == .sticky else { return .none }
        return finish(.cancel)
    }

    /// The visible list changed while the session is open (window closed, app quit, a
    /// letter typed, …). Keeps a logical nearby selection; cancels when nothing is left,
    /// unless only the search left nothing (`isFiltered`): the text can still change (#208).
    public mutating func listChanged(
        itemCount count: Int, preferredIndex: Int?, isFiltered: Bool = false
    ) -> Command {
        guard isActive else { return .none }
        if count == 0, !isFiltered {
            return finish(.cancel)
        }
        itemCount = count
        selectedIndex = max(0, min(preferredIndex ?? selectedIndex, count - 1))
        return .select(index: selectedIndex)
    }

    /// Ends the session from any phase, including a pending close confirmation, when
    /// WindowHop is disabled, loses its permission, or hands off to Settings. Unlike
    /// `escape()` (which belongs to the dialog while confirming), every open phase
    /// returns `.cancel` so the controller releases all session-owned resources.
    public mutating func teardown() -> Command {
        guard isActive else { return .none }
        reset()
        return .cancel
    }

    /// Ends the session unconditionally (used when the engine shuts down mid-session).
    public mutating func reset() {
        phase = .inactive
        selectedIndex = 0
        itemCount = 0
        scope = .allWindows
    }

    private mutating func finish(_ command: Command) -> Command {
        phase = .inactive
        scope = .allWindows
        return command
    }
}
