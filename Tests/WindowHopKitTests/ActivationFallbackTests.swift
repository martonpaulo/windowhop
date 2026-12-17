import Testing

@testable import WindowHopKit

/// The whole-app frontmost fall-back runs only when activation did not take (#41).
struct ActivationFallbackTests {
    @Test func noFallbackWhenTheTargetIsFocused() {
        #expect(!ActivationFallback.isNeeded(focusedPID: 42, previousPID: 7, targetPID: 42))
        #expect(!ActivationFallback.isNeeded(focusedPID: 42, previousPID: 42, targetPID: 42))
    }

    @Test func fallbackWhenThePreviousAppKeepsFocus() {
        #expect(ActivationFallback.isNeeded(focusedPID: 7, previousPID: 7, targetPID: 42))
    }

    /// The person chose a third app within the delay: never pull the target back
    /// in front of it (#197).
    @Test func noFallbackWhenAThirdAppCameForward() {
        #expect(!ActivationFallback.isNeeded(focusedPID: 99, previousPID: 7, targetPID: 42))
    }

    @Test func fallbackWhenFocusIsUnknown() {
        #expect(ActivationFallback.isNeeded(focusedPID: nil, previousPID: 7, targetPID: 42))
        #expect(ActivationFallback.isNeeded(focusedPID: 7, previousPID: nil, targetPID: 42))
    }
}
