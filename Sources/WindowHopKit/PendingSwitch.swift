import Foundation

/// The last switch, until macOS shows it (#177). The target app answers a little
/// later, so a second quick press still finds the old window first and would choose
/// the same target again instead of the way back.
///
/// It never changes the order of use: a switch that macOS refused must be possible
/// to repeat, so this counts only while nobody can have seen a refusal yet, or
/// while the target's app is in front and its window is about to be reported.
struct PendingSwitch<ID: Hashable> {
    /// Shorter than the time a person needs to see that nothing happened.
    static var unseenTime: TimeInterval { 0.15 }
    static var reportTime: TimeInterval { 1 }

    /// The first window of the list the choice was made in.
    let origin: ID
    let target: ID
    let targetProcess: pid_t?
    let time: TimeInterval

    /// Whether the switch is still on its way, seen from a session that starts `now`.
    func isOnItsWay(frontmostProcess: pid_t?, now: TimeInterval) -> Bool {
        let elapsed = now - time
        if elapsed < Self.unseenTime { return true }
        return elapsed < Self.reportTime && targetProcess != nil && targetProcess == frontmostProcess
    }

    /// `ids` as they are once the switch has landed: the target first, when the old
    /// window still is.
    func landed(in ids: [ID]) -> [ID] {
        guard ids.first == origin, origin != target, ids.contains(target) else { return ids }
        return [target] + ids.filter { $0 != target }
    }
}
