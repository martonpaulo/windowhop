import Testing

@testable import WindowHopKit

/// The app comes forward once, after its window when it answers and at the time
/// limit when it does not (#196), and never for a switch that a newer one replaced.
@MainActor
struct ActivationSequenceTests {
    @MainActor
    private final class Switch {
        var events: [String] = []
        var isNewest = true
        lazy var sequence = ActivationSequence(
            isNewest: { [unowned self] in isNewest },
            activate: { [unowned self] in events.append("activate") },
            superseded: { [unowned self] in events.append("superseded") })
    }

    @Test func anAppThatAnswersIsActivatedAfterItsWindowAndOnlyOnce() {
        let test = Switch()
        test.events.append("raise")
        test.sequence.settle()  // the steps are done
        test.sequence.settle()  // the limit passes
        #expect(test.events == ["raise", "activate"])
    }

    /// Before, the activation waited for the raise of an app that was stuck.
    @Test func anAppThatDoesNotAnswerIsActivatedAtTheLimit() {
        let test = Switch()
        test.sequence.settle()  // the limit passes first
        test.events.append("raise")
        test.sequence.settle()  // the app answers at last
        #expect(test.events == ["activate", "raise"])
    }

    @Test func aReplacedSwitchNeverActivatesItsApp() {
        let test = Switch()
        test.isNewest = false
        test.sequence.settle()
        test.isNewest = true
        test.sequence.settle()
        #expect(test.events == ["superseded"])
    }

    @Test func aMinimizedWindowIsRestoredFirstAndATabIsSelectedLast() {
        #expect(ActivationStep.steps(isMinimized: false, selectsTab: false) == [.makeMain, .raise])
        #expect(
            ActivationStep.steps(isMinimized: true, selectsTab: true) == [.restore, .makeMain, .raise, .selectTab])
    }
}
