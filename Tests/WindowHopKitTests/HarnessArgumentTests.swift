import Testing

@testable import WindowHopKit

/// A development flag without its value is an error, never a fall-through to
/// launching the app on screen (#180).
struct HarnessArgumentTests {
    private let flag = "--render-ui"

    @Test func aFlagThatIsNotGivenIsAbsent() {
        #expect(HarnessArgument.parse(flag, in: ["WindowHop"]) == .absent)
    }

    @Test func aFlagWithItsValueGivesTheValue() {
        #expect(HarnessArgument.parse(flag, in: ["WindowHop", flag, "/tmp/shots"]) == .value("/tmp/shots"))
    }

    @Test(arguments: [
        ["WindowHop", "--render-ui"], ["WindowHop", "--render-ui", ""], ["WindowHop", "--render-ui", "--dark"],
    ])
    func aFlagWithoutAUsableValueIsMissingItsValue(arguments: [String]) {
        #expect(HarnessArgument.parse(flag, in: arguments) == .missingValue)
    }
}
