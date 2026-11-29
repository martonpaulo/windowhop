import AppKit
import WindowHopCore
import WindowHopKit

/// The render harness's sample Diagnostics rows (#157).
extension DebugHarness {
    /// Diagnostics rows a render swaps in place: the pane reloads through the
    /// same change handler the engine calls.
    @MainActor
    final class DemoDiagnostics {
        var apps = DebugHarness.demoDiagnosticsApps()
        var handler: (@MainActor () -> Void)?

        var source: DiagnosticsSource {
            DiagnosticsSource(
                load: { [unowned self] in self.apps }, rescan: {},
                observe: { [unowned self] in self.handler = $0 })
        }

        func show(_ apps: [AppDiagnostics]) {
            self.apps = apps
            handler?()
        }
    }

    /// Sample Diagnostics rows: every observer state, a kept-out window and a
    /// window that is not an actual one; `count` repeats them for a long list.
    static func demoDiagnosticsApps(count: Int = 6) -> [AppDiagnostics] {
        func windows(_ outcomes: [WindowEligibility.Outcome]) -> WindowCounts {
            var counts = WindowCounts()
            for outcome in outcomes { counts.add(outcome) }
            return counts
        }
        let samples: [(String, String?, ObserverStatus, WindowCounts)] = [
            ("Safari", "com.apple.Safari", .observing, windows([.shown, .shown, .shown, .excluded(.minimized)])),
            ("Calculator", "com.apple.calculator", .gaveUp, windows([])),
            ("Finder", "com.apple.finder", .observing, windows([.shown, .notActual])),
            ("Mail", "com.apple.mail", .starting, windows([.shown, .excluded(.otherSpace)])),
            ("Legacy Helper", nil, .refused, windows([])),
            ("Menu Bar Agent", "com.example.agent", .notObserved, windows([])),
        ]
        return (0..<count).map { index in
            let sample = samples[index % samples.count]
            let name = index < samples.count ? sample.0 : "\(sample.0) \(index / samples.count + 1)"
            return AppDiagnostics(
                pid: Int32(index + 1), name: name, bundleIdentifier: sample.1,
                status: sample.2, windows: sample.3)
        }
    }

    /// Diagnostics with no app and with a list taller than the pane.
    static func diagnosticsRenders(
        paneNames: [String], appearances: [(String, NSAppearance.Name)]
    ) -> [SettingsRender] {
        guard let index = paneNames.firstIndex(of: "diagnostics") else { return [] }
        return [("empty", [AppDiagnostics]()), ("many", demoDiagnosticsApps(count: 30))]
            .flatMap { name, apps in
                appearances.map { suffix, appearance in
                    SettingsRender(
                        index: index, name: "diagnostics-\(name)" + suffix,
                        appearance: appearance, mode: nil, bound: .none, diagnostics: apps)
                }
            }
    }
}
