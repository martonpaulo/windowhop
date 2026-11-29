import Foundation
import Testing

@testable import WindowHopKit

struct ObserverStatusTests {
    private func failed(retryable: Bool, attempts: Int = 1) -> ObserverLifecycle {
        var lifecycle = ObserverLifecycle(maxAttempts: attempts, retryDelay: 0.5)
        _ = lifecycle.handle(.start)
        _ = lifecycle.handle(.subscriptionFailed(generation: 1, retryable: retryable))
        return lifecycle
    }

    private func status(_ lifecycle: ObserverLifecycle, prohibited: Bool = false) -> ObserverStatus? {
        ObserverStatus.classify(
            phase: lifecycle.phase, lastFailure: lifecycle.lastFailure, isProhibited: prohibited)
    }

    @Test func readyIsObserving() {
        var lifecycle = ObserverLifecycle(maxAttempts: 3, retryDelay: 0.5)
        _ = lifecycle.handle(.start)
        _ = lifecycle.handle(.subscriptionSucceeded(generation: 1))
        #expect(status(lifecycle) == .observing)
    }

    @Test func subscribingAndNeverStartedAreStarting() {
        var lifecycle = ObserverLifecycle(maxAttempts: 3, retryDelay: 0.5)
        #expect(status(lifecycle) == .starting)
        _ = lifecycle.handle(.start)
        #expect(status(lifecycle) == .starting)
    }

    @Test func exhaustedRetriesAreGaveUp() {
        #expect(status(failed(retryable: true)) == .gaveUp)
    }

    @Test func aNotRetryableAnswerIsRefused() {
        #expect(status(failed(retryable: false)) == .refused)
    }

    @Test func aFailedReviveIsGaveUp() {
        var lifecycle = failed(retryable: true)
        _ = lifecycle.handle(.revive)
        #expect(status(lifecycle) == .starting)
        _ = lifecycle.handle(.subscriptionFailed(generation: 2, retryable: true))
        #expect(status(lifecycle) == .gaveUp)
    }

    @Test func prohibitedWinsOverEveryPhase() {
        #expect(status(failed(retryable: false), prohibited: true) == .notObserved)
        #expect(status(ObserverLifecycle(maxAttempts: 1, retryDelay: 0), prohibited: true) == .notObserved)
    }

    @Test func stoppedIsNotListed() {
        var lifecycle = ObserverLifecycle(maxAttempts: 1, retryDelay: 0)
        _ = lifecycle.handle(.stop)
        #expect(status(lifecycle) == nil)
    }

    @Test func everyStatusHasAName() {
        for status in ObserverStatus.allCases { #expect(!status.displayName.isEmpty) }
        for reason in WindowEligibility.ExclusionReason.allCases { #expect(!reason.displayName.isEmpty) }
    }
}

struct DiagnosticsReportTests {
    private let version = AppVersion(infoDictionary: [
        "CFBundleShortVersionString": "2.1.0", "CFBundleVersion": "20100",
    ])

    private func counts(_ outcomes: [WindowEligibility.Outcome]) -> WindowCounts {
        var counts = WindowCounts()
        for outcome in outcomes { counts.add(outcome) }
        return counts
    }

    @Test func countsDeriveTrackedFromEveryOutcome() {
        let windows = counts([.shown, .shown, .notActual, .excluded(.minimized), .excluded(.otherSpace)])
        #expect(windows.tracked == 5)
        #expect(windows.shown == 2)
        #expect(windows.notActual == 1)
        #expect(windows.excludedSummary == "minimized 1, otherSpace 1")
    }

    @Test func reportHoldsNamesStatusesCountsAndVersions() throws {
        let report = DiagnosticsReport.text(
            apps: [
                AppDiagnostics(
                    pid: 1, name: "Safari", bundleIdentifier: "com.apple.Safari",
                    status: .observing, windows: counts([.shown, .excluded(.minimized)])),
                AppDiagnostics(
                    pid: 2, name: "Calculator", bundleIdentifier: "com.apple.calculator",
                    status: .gaveUp, windows: WindowCounts()),
            ],
            appVersion: version, macOSVersion: "Version 26.1 (Build 25B78)")
        #expect(report.contains("WindowHop: 2.1.0 (20100)"))
        #expect(report.contains("macOS: Version 26.1 (Build 25B78)"))
        #expect(
            report.contains(
                "Safari (com.apple.Safari): Observing; tracked 2, shown 1, notActual 0; excluded [minimized 1]"))
        #expect(report.contains("Calculator (com.apple.calculator): Gave up; tracked 0"))
        // a problem is listed first
        let calculator = try #require(report.range(of: "Calculator"))
        let safari = try #require(report.range(of: "Safari"))
        #expect(calculator.lowerBound < safari.lowerBound)
    }

    @Test func aMissingNameOrBundleIdentifierGetsAPlaceholder() {
        let report = DiagnosticsReport.text(
            apps: [
                AppDiagnostics(
                    pid: 7, name: nil, bundleIdentifier: nil, status: .starting, windows: WindowCounts())
            ],
            appVersion: version, macOSVersion: "Version 26.1")
        #expect(report.contains("Unnamed app (no bundle identifier): Starting"))
    }

    @Test func anAppWindowHopDoesNotHearHasUnknownWindows() {
        func app(_ status: ObserverStatus, _ outcomes: [WindowEligibility.Outcome]) -> AppDiagnostics {
            AppDiagnostics(pid: 1, name: "App", bundleIdentifier: nil, status: status, windows: counts(outcomes))
        }
        #expect(app(.gaveUp, []).windowsUnknown)
        #expect(app(.refused, []).windowsUnknown)
        #expect(app(.notObserved, []).windowsUnknown)
        #expect(!app(.observing, []).windowsUnknown)
        #expect(!app(.gaveUp, [.shown]).windowsUnknown)
    }

    @Test func rescanSummaryCountsTheAppsStillNotAnswering() {
        func app(_ status: ObserverStatus) -> AppDiagnostics {
            AppDiagnostics(pid: 1, name: "App", bundleIdentifier: nil, status: status, windows: WindowCounts())
        }
        #expect(AppDiagnostics.rescanSummary([app(.observing)]) == "Rescanned. Every app answers.")
        #expect(
            AppDiagnostics.rescanSummary([app(.gaveUp), app(.observing)])
                == "Rescanned. 1 app is still not answering.")
        #expect(
            AppDiagnostics.rescanSummary([app(.gaveUp), app(.refused), app(.notObserved)])
                == "Rescanned. 2 apps are still not answering.")
    }
}
