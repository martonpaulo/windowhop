import Foundation
import os

/// Diagnostics through the unified log, one `Logger` per area. Read them with
/// `log stream --level debug --predicate 'subsystem == "<id>"'`, where `<id>` is the bundle
/// identifier, or `WindowHop` for the unbundled `swift build` binary.
///
/// Privacy: the unified log redacts dynamic values unless they are marked. Messages here
/// log counts, phases, commands, display placement and frames, so those values are
/// `privacy: .public`. A window title, app name, path or any other user content must be
/// `privacy: .private`.
///
/// Every message is `debug`, which macOS does not store, except the rare events of
/// `StoredEvent`.
///
/// `os` stays out of the Kit, which remains Foundation-only (#100).
package enum Log {
    /// The bundle identifier, read at runtime; the process name only for the unbundled
    /// development binary, so no literal identifier lives in code.
    package static let subsystem = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName

    package static let input = Logger(subsystem: subsystem, category: "input")
    package static let session = Logger(subsystem: subsystem, category: "session")
    package static let panel = Logger(subsystem: subsystem, category: "panel")
    package static let windows = Logger(windowsLog)
    package static let previews = Logger(subsystem: subsystem, category: "previews")
    package static let updates = Logger(subsystem: subsystem, category: "updates")
    package static let lifecycle = Logger(subsystem: subsystem, category: "lifecycle")

    /// Kept for `isWindowsDebugEnabled`: `Logger` cannot report whether a level is enabled.
    private static let windowsLog = OSLog(subsystem: subsystem, category: "windows")

    /// Guards a debug trace whose inputs are expensive to compute, not only to format.
    package static var isWindowsDebugEnabled: Bool { windowsLog.isEnabled(type: .debug) }

    /// The only messages macOS keeps, at `notice` level, so that a failure can be read
    /// after it happened (#200; `docs/testing.md` has the command). A case holds numbers
    /// only: no title, app name or path can reach a stored message. None of them happens
    /// on every switch.
    package enum StoredEvent: Equatable, Sendable {
        /// An app never answered Accessibility, so WindowHop stopped listening to it.
        case observerGaveUp(pid: pid_t)
        case observerRecovered(pid: pid_t)
        /// The switch to `pid` was refused, and the fall-back asked it to come forward.
        case activationFallback(pid: pid_t)
        case eventTapTurnedOnAgain(EventTapStop)
        /// macOS refused the event tap, so the shortcuts stay native until it is made.
        case eventTapNotCreated
        case sessionUnavailable(trackedWindows: Int)
        case sessionUsable(removedWindows: Int)
        /// Windows the pass after the session came back found dead.
        case recoveryRemoved(windows: Int, pid: pid_t)
    }

    /// What macOS gave as the reason for disabling the event tap.
    package enum EventTapStop: String, Sendable {
        case timeout
        case userInput = "user input"
        /// No notice came: WindowHop found the tap off, after a sleep or a long stall.
        case foundOff = "found off"
    }

    package static func store(_ event: StoredEvent) {
        switch event {
        case .observerGaveUp(let pid):
            windows.notice("observer pid=\(pid, privacy: .public) gave up")
        case .observerRecovered(let pid):
            windows.notice("observer pid=\(pid, privacy: .public) recovered")
        case .activationFallback(let pid):
            session.notice("activation fall-back ran for pid=\(pid, privacy: .public)")
        case .eventTapTurnedOnAgain(let stop):
            input.notice("event tap turned on again, it was disabled: \(stop.rawValue, privacy: .public)")
        case .eventTapNotCreated:
            input.notice("event tap not created, shortcuts stay native")
        case .sessionUnavailable(let count):
            windows.notice("session unavailable, \(count, privacy: .public) window(s) tracked")
        case .sessionUsable(let count):
            windows.notice("session usable again, \(count, privacy: .public) window(s) removed meanwhile")
        case .recoveryRemoved(let count, let pid):
            windows.notice(
                "session recovery removed \(count, privacy: .public) window(s) of pid=\(pid, privacy: .public)")
        }
    }
}
