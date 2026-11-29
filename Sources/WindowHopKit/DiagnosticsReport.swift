import Foundation

/// How many of one app's tracked windows the switcher shows, and why it keeps
/// each other one out (#157). The snapshot trace and Settings › Diagnostics
/// both count through `add`, so their numbers agree by construction.
public struct WindowCounts: Equatable, Sendable {
    public private(set) var shown = 0
    /// Tracked windows judged not an actual window (a panel, a sheet).
    public private(set) var notActual = 0
    public private(set) var excluded: [WindowEligibility.ExclusionReason: Int] = [:]

    public init() {}

    public var tracked: Int { shown + notActual + excluded.values.reduce(0, +) }

    public mutating func add(_ outcome: WindowEligibility.Outcome) {
        switch outcome {
        case .shown: shown += 1
        case .notActual: notActual += 1
        case .excluded(let reason): excluded[reason, default: 0] += 1
        }
    }

    /// "minimized 1, otherSpace 2", in `ExclusionReason.allCases` order, with
    /// the trace's raw names; empty when nothing is kept out by a rule.
    public var excludedSummary: String {
        WindowEligibility.ExclusionReason.allCases
            .compactMap { reason in excluded[reason].map { "\(reason.rawValue) \($0)" } }
            .joined(separator: ", ")
    }
}

/// One tracked app as Settings › Diagnostics shows it. It holds no window
/// title, document path or URL, so no window content can reach the report.
public struct AppDiagnostics: Equatable, Sendable, Identifiable {
    public let pid: Int32
    public let name: String?
    public let bundleIdentifier: String?
    public let status: ObserverStatus
    public let windows: WindowCounts

    public init(
        pid: Int32, name: String?, bundleIdentifier: String?,
        status: ObserverStatus, windows: WindowCounts
    ) {
        self.pid = pid
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.status = status
        self.windows = windows
    }

    public var id: Int32 { pid }

    /// The name, or a placeholder for an app that reports none.
    public var displayName: String {
        name.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "Unnamed app")
    }

    /// WindowHop knows none of the app's windows because it does not hear the
    /// app: "0 of 0 shown" would read as nothing missing.
    public var windowsUnknown: Bool {
        status != .observing && windows.tracked == 0
    }

    /// What **Rescan** found, said after the reload that follows it.
    public static func rescanSummary(_ apps: [AppDiagnostics]) -> String {
        let unanswered = apps.filter(\.status.isProblem).count
        guard unanswered > 0 else { return String(localized: "Rescanned. Every app answers.") }
        if unanswered == 1 { return String(localized: "Rescanned. 1 app is still not answering.") }
        return String(
            localized: "Rescanned. \(unanswered) apps are still not answering.",
            comment: "The placeholder is how many apps gave up or refused after a rescan, more than one.")
    }

    /// Problems first, then by name, so an app that explains a missing window
    /// is at the top.
    public static func ordered(_ apps: [AppDiagnostics]) -> [AppDiagnostics] {
        apps.sorted { lhs, rhs in
            if lhs.status.isProblem != rhs.status.isProblem { return lhs.status.isProblem }
            let order = lhs.displayName.localizedStandardCompare(rhs.displayName)
            return order == .orderedSame ? lhs.pid < rhs.pid : order == .orderedAscending
        }
    }
}

/// The plain-text report **Copy report** puts on the pasteboard (#157). It
/// carries app names, bundle identifiers, observer states and window counts,
/// plus both versions, and nothing a window contains.
public enum DiagnosticsReport {
    public static func text(
        apps: [AppDiagnostics], appVersion: AppVersion, macOSVersion: String
    ) -> String {
        var lines = [
            "WindowHop diagnostics",
            "WindowHop: \(appVersion.displayVersion)",
            "macOS: \(macOSVersion)",
            "",
        ]
        if apps.isEmpty { lines.append("No apps tracked.") }
        for app in AppDiagnostics.ordered(apps) {
            let bundle = app.bundleIdentifier.flatMap { $0.isEmpty ? nil : $0 } ?? "no bundle identifier"
            let counts = app.windows
            var line =
                "\(app.displayName) (\(bundle)): \(app.status.displayName); "
                + "tracked \(counts.tracked), shown \(counts.shown), notActual \(counts.notActual)"
            let excluded = counts.excludedSummary
            if !excluded.isEmpty { line += "; excluded [\(excluded)]" }
            lines.append(line)
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
