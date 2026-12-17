import Foundation

/// Asks many windows one question each on the one Accessibility queue. An app that
/// does not answer makes each question wait for the whole timeout, so it is asked
/// once and its other windows are left for the next pass; the windows of every
/// other app are not held back by it.
public enum WindowProbe {
    public enum Reply<Answer> {
        case answer(Answer)
        /// The app did not answer in time.
        case silent
    }

    public static func ask<Window, App: Hashable, Answer>(
        _ windows: [Window], app: (Window) -> App?, question: (Window) -> Reply<Answer>
    ) -> [(window: Window, answer: Answer)] {
        var silent: Set<App> = []
        var answers: [(window: Window, answer: Answer)] = []
        for window in windows {
            let owner = app(window)
            if let owner, silent.contains(owner) { continue }
            switch question(window) {
            case .answer(let answer): answers.append((window, answer))
            case .silent: if let owner { silent.insert(owner) }
            }
        }
        return answers
    }
}

/// When a window that just opened is read again. An app can announce a window
/// before it answers for it, or before the window has a size; taken as final, that
/// first read left the window out until the app was seen again.
public enum NewWindowRead {
    /// The waits before each further read, so a window that never gets a size, such
    /// as a helper window, costs three short reads and no more.
    public static let delays: [TimeInterval] = [0.25, 0.5, 1]

    /// The wait before read number `attempt` + 1, or nil when the last one stands.
    /// `size` is nil when the app did not answer or named no size.
    public static func delay(afterAttempt attempt: Int, size: CGSize?) -> TimeInterval? {
        guard delays.indices.contains(attempt), (size?.width ?? 0) <= 1 || (size?.height ?? 0) <= 1 else {
            return nil
        }
        return delays[attempt]
    }
}

/// The places of windows that just went away, for the window that takes over. Some
/// apps rebuild a window: the old one is destroyed and a new one stands in the same
/// place, and entering last, as any new window does, would lose its turn.
public struct VacatedPlaces<App: Hashable> {
    private var places: [App: [(frame: CGRect, place: MRUPlace)]] = [:]

    public init() {}

    public mutating func record(app: App, frame: CGRect?, place: MRUPlace) {
        guard let frame else { return }
        places[app, default: []].append((frame, place))
    }

    /// The place of the window of `app` that stood exactly at `frame`, once.
    public mutating func take(app: App, frame: CGRect?) -> MRUPlace? {
        guard let frame, let index = places[app]?.firstIndex(where: { $0.frame == frame }) else { return nil }
        return places[app]?.remove(at: index).place
    }

    public mutating func clear(app: App) {
        places[app] = nil
    }
}
