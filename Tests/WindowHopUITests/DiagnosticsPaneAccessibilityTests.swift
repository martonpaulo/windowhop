import AppKit
import ApplicationServices
import Testing
import WindowHopKit

@testable import WindowHopUI

extension SharedAppState {
    /// What VoiceOver hears from Settings › Diagnostics (#157): each app as its
    /// name, its observer state in words and its shown windows, every control
    /// labelled, and Rescan before Copy Report in reading order. The pane is
    /// hosted off screen, never in a window.
    @Suite(.enabled("needs Accessibility trust to ask the app") { AXIsProcessTrusted() })
    @MainActor
    struct DiagnosticsPaneAccessibilityTests {
        private typealias Element = AppearanceModePickerAccessibilityTests.Element

        private static let apps = [
            AppDiagnostics(
                pid: 1, name: "Calculator", bundleIdentifier: "com.apple.calculator",
                status: .gaveUp, windows: WindowCounts()),
            AppDiagnostics(
                pid: 2, name: "Safari", bundleIdentifier: "com.apple.Safari",
                status: .observing,
                windows: {
                    var counts = WindowCounts()
                    for outcome in [WindowEligibility.Outcome.shown, .excluded(.minimized)] {
                        counts.add(outcome)
                    }
                    return counts
                }()),
        ]

        private func elements() async -> [Element] {
            let model = DiagnosticsModel(source: .fixed(Self.apps))
            model.queueReload()
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
            #expect(model.loaded)
            return AppearanceModePickerAccessibilityTests.elements(
                of: DiagnosticsPane(model: model, accessibility: SystemAccess.fixed().accessibility),
                size: NSSize(width: 620, height: 700))
        }

        @Test func eachAppSaysItsStateInWords() async {
            let labels = await elements().compactMap(\.label)
            #expect(labels.contains("Calculator, Gave up, Windows unknown"), "\(labels)")
            #expect(labels.contains("Safari, Observing, 1 of 2 shown"), "\(labels)")
        }

        @Test func rescanComesBeforeCopyReportAndEveryButtonIsLabelled() async {
            let buttons = await elements().filter { $0.role == NSAccessibility.Role.button.rawValue }
            let labels = buttons.map(\.label)
            #expect(buttons.allSatisfy { !($0.label ?? "").isEmpty }, "\(labels)")
            let rescan = labels.firstIndex(of: "Rescan")
            let copy = labels.firstIndex(of: "Copy Report")
            #expect(rescan != nil && copy != nil, "\(labels)")
            if let rescan, let copy { #expect(rescan < copy) }
        }
    }
}
