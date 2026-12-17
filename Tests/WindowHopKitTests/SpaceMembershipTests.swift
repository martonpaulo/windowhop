import Testing

@testable import WindowHopKit

/// A Space-change re-enumeration may fail. A failed read must keep each window where
/// it was last seen; only a successful read, even an empty one, may move it.
struct SpaceMembershipTests {
    private let tracked = ["a", "b", "c"]

    @Test func timeoutPreservesLastKnownLocation() {
        let result = SpaceMembership.reconcile(tracked: tracked, enumeration: WindowEnumeration<String>.unavailable)
        #expect(result.currentSpace.isEmpty, "no flag may change on a failed read")
        #expect(result.suspects.isEmpty, "a busy app's windows are not dead")
    }

    @Test func invalidApplicationPreservesFlagsAndSuspectsEveryWindow() {
        let result = SpaceMembership.reconcile(
            tracked: tracked,
            enumeration: WindowEnumeration<String>.applicationInvalid)
        #expect(result.currentSpace.isEmpty)
        #expect(result.suspects == tracked)
    }

    @Test func emptySuccessMarksWindowsOffSpace() {
        let result = SpaceMembership.reconcile(tracked: tracked, enumeration: .listed([]))
        #expect(result.currentSpace == ["a": false, "b": false, "c": false])
        #expect(result.suspects == tracked)
    }

    @Test func normalSuccessSetsFlagsAndSuspectsTheAbsent() {
        let result = SpaceMembership.reconcile(tracked: tracked, enumeration: .listed(["a", "c", "new"]))
        #expect(
            result.currentSpace == ["a": true, "b": false, "c": true],
            "untracked listed windows are discovered elsewhere, not flagged here")
        #expect(result.suspects == ["b"])
    }

    @Test func laterSuccessConvergesAfterTimeout() {
        var flags = ["a": true, "b": true, "c": false]
        for enumeration: WindowEnumeration<String> in [.unavailable, .listed(["c"])] {
            let result = SpaceMembership.reconcile(tracked: tracked, enumeration: enumeration)
            flags.merge(result.currentSpace) { _, new in new }
        }
        #expect(flags == ["a": false, "b": false, "c": true])
    }
}
