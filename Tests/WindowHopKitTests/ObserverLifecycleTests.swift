import Foundation
import Testing

@testable import WindowHopKit

struct ObserverLifecycleTests {
    private func makeLifecycle(attempts: Int = 3) -> ObserverLifecycle {
        ObserverLifecycle(maxAttempts: attempts, retryDelay: 0.5)
    }

    @Test func startSubscribesWithAFirstGeneration() {
        var lifecycle = makeLifecycle()
        #expect(lifecycle.handle(.start) == [.subscribe(generation: 1)])
        #expect(lifecycle.isCurrent(1))
    }

    @Test func stopWhileSubscribingIgnoresLaterSuccess() {
        var lifecycle = makeLifecycle()
        _ = lifecycle.handle(.start)
        #expect(lifecycle.handle(.stop) == [.removeObserver])
        #expect(lifecycle.handle(.subscriptionSucceeded(generation: 1)) == [])
        #expect(lifecycle.phase == .stopped)
        #expect(!lifecycle.isCurrent(1))
    }

    @Test func retryAfterStopIsDropped() {
        var lifecycle = makeLifecycle()
        _ = lifecycle.handle(.start)
        #expect(
            lifecycle.handle(.subscriptionFailed(generation: 1, retryable: true)) == [
                .scheduleRetry(generation: 1, delay: 0.5)
            ])
        _ = lifecycle.handle(.stop)
        #expect(lifecycle.handle(.retryDue(generation: 1)) == [])
        #expect(lifecycle.phase == .stopped)
    }

    @Test func startAfterStopDoesNotReviveTheObserver() {
        var lifecycle = makeLifecycle()
        _ = lifecycle.handle(.start)
        _ = lifecycle.handle(.subscriptionSucceeded(generation: 1))
        _ = lifecycle.handle(.stop)
        #expect(lifecycle.handle(.start) == [])
        #expect(lifecycle.handle(.stop) == [])
        #expect(lifecycle.phase == .stopped)
    }

    @Test func restartUsesANewGenerationAndIgnoresOldResults() {
        var lifecycle = makeLifecycle()
        _ = lifecycle.handle(.start)
        // the app refused the notification; a later eligibility change restarts
        #expect(lifecycle.handle(.subscriptionFailed(generation: 1, retryable: false)) == [])
        #expect(lifecycle.phase == .idle)
        #expect(!lifecycle.hasGivenUp, "a refusal is an answer (#200)")
        #expect(lifecycle.handle(.start) == [.subscribe(generation: 2)])
        #expect(lifecycle.handle(.subscriptionSucceeded(generation: 1)) == [])
        #expect(lifecycle.handle(.retryDue(generation: 1)) == [])
        #expect(!lifecycle.isCurrent(1))
        #expect(
            lifecycle.handle(.subscriptionSucceeded(generation: 2)) == [
                .subscribeRemainingNotifications(generation: 2), .discoverWindows(generation: 2),
            ])
    }

    @Test func retriesStopWhenAttemptsAreExhausted() {
        var lifecycle = makeLifecycle(attempts: 3)
        _ = lifecycle.handle(.start)
        for _ in 1...2 {
            #expect(
                lifecycle.handle(.subscriptionFailed(generation: 1, retryable: true)) == [
                    .scheduleRetry(generation: 1, delay: 0.5)
                ])
            #expect(lifecycle.handle(.retryDue(generation: 1)) == [.subscribe(generation: 1)])
        }
        // third attempt fails: no fourth
        #expect(lifecycle.handle(.subscriptionFailed(generation: 1, retryable: true)) == [])
        #expect(lifecycle.phase == .idle)
        #expect(lifecycle.handle(.start) == [.subscribe(generation: 2)])
    }

    /// #156: an app that stayed unresponsive through every launch retry was never
    /// observed again; a later session or activation must give it another chance.
    @Test func reviveAfterExhaustedRetriesSubscribesAndDiscovers() {
        var lifecycle = makeLifecycle(attempts: 1)
        _ = lifecycle.handle(.start)
        _ = lifecycle.handle(.subscriptionFailed(generation: 1, retryable: true))
        #expect(lifecycle.phase == .idle)
        #expect(lifecycle.handle(.revive) == [.subscribe(generation: 2)])
        #expect(
            lifecycle.handle(.subscriptionSucceeded(generation: 2)) == [
                .subscribeRemainingNotifications(generation: 2), .discoverWindows(generation: 2),
            ])
        #expect(lifecycle.phase == .ready(generation: 2))
    }

    /// The stored log gets one message per failure and one per recovery, never one per
    /// session while an app stays unresponsive (#200).
    @Test func givingUpStaysTrueThroughFailedRevivesUntilTheAppAnswers() {
        var lifecycle = makeLifecycle(attempts: 1)
        let steps: [(ObserverLifecycle.Event, hasGivenUp: Bool)] = [
            (.start, false), (.subscriptionFailed(generation: 1, retryable: true), true),
            (.revive, true), (.subscriptionFailed(generation: 2, retryable: true), true),
            (.revive, true), (.subscriptionSucceeded(generation: 3), false),
        ]
        for (event, hasGivenUp) in steps {
            _ = lifecycle.handle(event)
            #expect(lifecycle.hasGivenUp == hasGivenUp, "\(event)")
        }
    }

    @Test func reviveMakesOneAttemptAndSchedulesNoRetry() {
        var lifecycle = makeLifecycle(attempts: 3)
        _ = lifecycle.handle(.start)
        _ = lifecycle.handle(.subscriptionFailed(generation: 1, retryable: false))
        #expect(lifecycle.handle(.revive) == [.subscribe(generation: 2)])
        // a hung app answers .cannotComplete again: back to idle, no retry storm
        #expect(lifecycle.handle(.subscriptionFailed(generation: 2, retryable: true)) == [])
        #expect(lifecycle.phase == .idle)
        #expect(lifecycle.handle(.revive) == [.subscribe(generation: 3)])
    }

    @Test func reviveLeavesARunningOrEstablishedSubscriptionAlone() {
        var lifecycle = makeLifecycle()
        _ = lifecycle.handle(.start)
        #expect(lifecycle.handle(.revive) == [])
        #expect(lifecycle.phase == .subscribing(generation: 1, attemptsLeft: 3))
        _ = lifecycle.handle(.subscriptionSucceeded(generation: 1))
        #expect(lifecycle.handle(.revive) == [])
        #expect(lifecycle.phase == .ready(generation: 1))
    }

    @Test func reviveNeverRevivesAStoppedObserver() {
        var lifecycle = makeLifecycle()
        _ = lifecycle.handle(.start)
        _ = lifecycle.handle(.stop)
        #expect(lifecycle.handle(.revive) == [])
        #expect(lifecycle.phase == .stopped)
    }

    @Test func discoveryIsRequestedOnceForTheFirstSuccess() {
        var lifecycle = makeLifecycle()
        _ = lifecycle.handle(.start)
        #expect(
            lifecycle.handle(.subscriptionSucceeded(generation: 1)) == [
                .subscribeRemainingNotifications(generation: 1), .discoverWindows(generation: 1),
            ])
        #expect(lifecycle.handle(.subscriptionSucceeded(generation: 1)) == [])
        #expect(lifecycle.phase == .ready(generation: 1))
    }

    @Test func repeatedStartWhileReadyDoesNotResubscribe() {
        var lifecycle = makeLifecycle()
        _ = lifecycle.handle(.start)
        #expect(lifecycle.handle(.start) == [], "an attempt is already in flight")
        _ = lifecycle.handle(.subscriptionSucceeded(generation: 1))
        #expect(lifecycle.handle(.start) == [])
        #expect(lifecycle.phase == .ready(generation: 1))
    }

    @Test func stopBeforeStartStillRemovesAndStaysStopped() {
        var lifecycle = makeLifecycle()
        #expect(lifecycle.handle(.stop) == [.removeObserver])
        #expect(lifecycle.handle(.start) == [])
    }
}

struct ObserverLifecycleFailureTests {
    @Test func lastFailureIsRefusedWhenNotRetryable() {
        var lifecycle = ObserverLifecycle(maxAttempts: 3, retryDelay: 0.5)
        _ = lifecycle.handle(.start)
        _ = lifecycle.handle(.subscriptionFailed(generation: 1, retryable: false))
        #expect(lifecycle.phase == .idle)
        #expect(lifecycle.lastFailure == .refused)
    }

    @Test func lastFailureIsExhaustedAfterRetries() {
        var lifecycle = ObserverLifecycle(maxAttempts: 2, retryDelay: 0.5)
        _ = lifecycle.handle(.start)
        _ = lifecycle.handle(.subscriptionFailed(generation: 1, retryable: true))
        #expect(lifecycle.lastFailure == nil)
        _ = lifecycle.handle(.retryDue(generation: 1))
        _ = lifecycle.handle(.subscriptionFailed(generation: 1, retryable: true))
        #expect(lifecycle.phase == .idle)
        #expect(lifecycle.lastFailure == .exhausted)
    }

    @Test func successClearsLastFailure() {
        var lifecycle = ObserverLifecycle(maxAttempts: 1, retryDelay: 0.5)
        _ = lifecycle.handle(.start)
        _ = lifecycle.handle(.subscriptionFailed(generation: 1, retryable: true))
        #expect(lifecycle.lastFailure == .exhausted)
        _ = lifecycle.handle(.revive)
        _ = lifecycle.handle(.subscriptionSucceeded(generation: 2))
        #expect(lifecycle.lastFailure == nil)
    }
}
