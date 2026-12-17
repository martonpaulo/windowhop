import Testing

@testable import WindowHopKit

struct AccessibilityLossTests {
    @Test func aLossThatIsOverAtOnceNeverAsksThePerson() {
        var loss = AccessibilityLoss()
        #expect(loss.review(isGranted: false, now: 10) == .stop(readAgainAfter: 1))
        #expect(loss.review(isGranted: true, now: 10.4) == .start)
        // and the next loss waits its full time again
        #expect(loss.review(isGranted: false, now: 10.6) == .stop(readAgainAfter: 1))
    }

    @Test func aSecondAnswerAfterTheWaitAsksThePerson() {
        var loss = AccessibilityLoss()
        _ = loss.review(isGranted: false, now: 10)
        #expect(loss.review(isGranted: false, now: 10.5) == .stop(readAgainAfter: 0.5))
        #expect(loss.review(isGranted: false, now: 11) == .askThePerson)
    }
}
