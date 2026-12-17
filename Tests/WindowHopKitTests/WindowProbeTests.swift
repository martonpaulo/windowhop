import Foundation
import Testing

@testable import WindowHopKit

/// One app that does not answer costs one timeout, not one per window.
struct WindowProbeTests {
    @Test func aSilentAppIsAskedOnceAndTheOthersAnswer() {
        var asked: [String] = []
        func question(_ window: String) -> WindowProbe.Reply<Bool> {
            asked.append(window)
            return window.hasPrefix("hung") ? .silent : .answer(true)
        }
        let windows = ["hung 1", "hung 2", "mail 1", "hung 3", "mail 2"]
        let answers = WindowProbe.ask(windows, app: { $0.prefix(4) }, question: question)
        #expect(asked == ["hung 1", "mail 1", "mail 2"])
        #expect(answers.map(\.window) == ["mail 1", "mail 2"])
    }
}

/// A window announced before it is ready is read again, a bounded number of times.
struct NewWindowReadTests {
    @Test func aReadWithNoAnswerOrNoSizeIsRepeated() {
        #expect(NewWindowRead.delay(afterAttempt: 0, size: nil) == NewWindowRead.delays[0])
        #expect(NewWindowRead.delay(afterAttempt: 1, size: .zero) == NewWindowRead.delays[1])
    }

    @Test func aReadyWindowIsReadOnceAndTheReadsEnd() {
        #expect(NewWindowRead.delay(afterAttempt: 0, size: CGSize(width: 800, height: 600)) == nil)
        #expect(NewWindowRead.delay(afterAttempt: NewWindowRead.delays.count, size: nil) == nil)
    }
}
