import Testing

@testable import WindowHopKit

/// The app comes forward after its window (#196), and never for a switch that a
/// newer one replaced.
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

    @Test func theNewestSwitchActivatesItsApp() {
        let test = Switch()
        test.sequence.stepsFinished()
        #expect(test.events == ["activate"])
    }

    /// Its steps were slow, and the person chose another window meanwhile.
    @Test func aReplacedSwitchNeverActivatesItsApp() {
        let test = Switch()
        test.isNewest = false
        test.sequence.stepsFinished()
        #expect(test.events == ["superseded"])
    }

    @Test func aMinimizedWindowIsRestoredFirstAndATabIsSelectedLast() {
        #expect(ActivationStep.steps(isMinimized: false, selectsTab: false) == [.makeMain, .raise])
        #expect(
            ActivationStep.steps(isMinimized: true, selectsTab: true) == [.restore, .makeMain, .raise, .selectTab])
    }
}
