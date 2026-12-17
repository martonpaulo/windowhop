import Foundation

/// What WindowHop does when macOS says that its Accessibility permission changed
/// (#177). macOS can report a loss that is over a moment later, so WindowHop stops
/// at once, which is always safe, and asks the person only after a second answer.
public struct AccessibilityLoss: Sendable {
    public enum Step: Equatable, Sendable {
        case start
        /// Stop, and read the permission again after this time.
        case stop(readAgainAfter: TimeInterval)
        case askThePerson
    }

    public static let confirmationTime: TimeInterval = 1

    private var deadline: TimeInterval?

    public init() {}

    /// `now` is the time of the answer. More notifications inside the confirmation
    /// time neither shorten nor extend it.
    public mutating func review(isGranted: Bool, now: TimeInterval) -> Step {
        guard !isGranted else {
            deadline = nil
            return .start
        }
        let due = deadline ?? now + Self.confirmationTime
        guard now < due else {
            deadline = nil
            return .askThePerson
        }
        deadline = due
        return .stop(readAgainAfter: due - now)
    }
}
