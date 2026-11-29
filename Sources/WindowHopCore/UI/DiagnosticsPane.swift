import AppKit
import SwiftUI
import WindowHopKit

/// What Settings › Diagnostics reads and acts on (#157). `AppDelegate` builds
/// it from the `WindowStore`; the render harness and tests pass fixed rows.
@MainActor
public struct DiagnosticsSource {
    let load: @MainActor () async -> [AppDiagnostics]
    let rescan: @MainActor () -> Void
    /// Installs the change handler while the pane is open, and nil when it closes.
    let observe: @MainActor ((@MainActor () -> Void)?) -> Void

    public init(
        load: @escaping @MainActor () async -> [AppDiagnostics],
        rescan: @escaping @MainActor () -> Void,
        observe: @escaping @MainActor ((@MainActor () -> Void)?) -> Void
    ) {
        self.load = load
        self.rescan = rescan
        self.observe = observe
    }

    /// The live engine: the store's diagnostics, its rescan and its second
    /// change consumer.
    public init(store: WindowStore) {
        self.init(
            load: { await store.diagnostics() },
            rescan: { store.rescan() },
            observe: { store.onDiagnosticsChange = $0 })
    }

    /// Fixed rows that never change, for renders and tests.
    public static func fixed(_ apps: [AppDiagnostics]) -> DiagnosticsSource {
        DiagnosticsSource(load: { apps }, rescan: {}, observe: { _ in })
    }
}

/// The pane's state: the rows of the latest load. It listens to the engine only
/// between `appear` and `disappear`, and reloads once per burst of changes.
@MainActor
@Observable
final class DiagnosticsModel {
    private(set) var apps: [AppDiagnostics] = []
    private(set) var loaded = false
    /// Set by **Copy Report** until the rows change or the pane closes.
    private(set) var reportCopied = false
    /// What the last **Rescan** found, kept current by each reload after it.
    private(set) var rescanSummary: String?
    @ObservationIgnored private var announceAfterReload = false
    @ObservationIgnored private let source: DiagnosticsSource
    @ObservationIgnored private var reloadQueued = false
    /// Only the latest load is applied, so a slow earlier one never wins.
    @ObservationIgnored private var loadGeneration = 0
    @ObservationIgnored private(set) var isListening = false

    init(source: DiagnosticsSource) {
        self.source = source
    }

    func appear() {
        isListening = true
        source.observe { [weak self] in self?.queueReload() }
        queueReload()
    }

    func disappear() {
        isListening = false
        reportCopied = false
        rescanSummary = nil
        source.observe(nil)
    }

    /// One reload per main-loop turn, however many events arrived in it.
    func queueReload() {
        guard !reloadQueued else { return }
        reloadQueued = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.reloadQueued = false
            self.loadGeneration += 1
            let generation = self.loadGeneration
            let apps = await self.source.load()
            guard generation == self.loadGeneration else { return }
            self.apply(AppDiagnostics.ordered(apps))
        }
    }

    private func apply(_ newApps: [AppDiagnostics]) {
        // a copied report no longer matches rows that changed
        if newApps != apps { reportCopied = false }
        apps = newApps
        loaded = true
        guard rescanSummary != nil else { return }
        let summary = AppDiagnostics.rescanSummary(newApps)
        rescanSummary = summary
        if announceAfterReload {
            announceAfterReload = false
            Self.announce(summary)
        }
    }

    func rescan() {
        source.rescan()
        reportCopied = false
        rescanSummary = AppDiagnostics.rescanSummary(apps)
        announceAfterReload = true
        queueReload()
    }

    private static func announce(_ text: String) {
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    /// The report for the rows shown, with the running build and macOS versions.
    func report(appVersion: AppVersion = .main) -> String {
        DiagnosticsReport.text(
            apps: apps, appVersion: appVersion,
            macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString)
    }

    func copyReport(to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        pasteboard.setString(report(), forType: .string)
        reportCopied = true
        Self.announce(String(localized: "Report copied to the clipboard"))
    }
}

/// The hosting controller of a pane that listens only while it is on screen:
/// AppKit calls these when the tab is selected or left, and when the window
/// opens or closes, which SwiftUI's `onDisappear` does not promise for a
/// retained window.
final class ListeningPaneController: NSHostingController<AnyView> {
    private let onAppear: () -> Void
    private let onDisappear: () -> Void

    init(rootView: AnyView, onAppear: @escaping () -> Void, onDisappear: @escaping () -> Void) {
        self.onAppear = onAppear
        self.onDisappear = onDisappear
        super.init(rootView: rootView)
    }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewWillAppear() {
        super.viewWillAppear()
        onAppear()
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        onDisappear()
    }
}

extension ObserverStatus {
    /// A symbol beside the status words, so the state never rests on colour.
    var symbol: String {
        switch self {
        case .observing: "checkmark.circle.fill"
        case .starting: "clock"
        case .gaveUp: "exclamationmark.triangle.fill"
        case .refused: "xmark.octagon.fill"
        case .notObserved: "minus.circle"
        }
    }

    var tint: Color {
        switch self {
        case .observing: .green
        case .starting, .notObserved: .secondary
        case .gaveUp: .orange
        case .refused: .red
        }
    }
}

struct DiagnosticsPane: View {
    let model: DiagnosticsModel
    /// Read when the pane is built; the empty state offers the setting.
    var accessibilityGranted = AccessibilityPermission.isGranted

    var body: some View {
        Form {
            // the actions first, so a long list never hides them
            Section {
                HStack {
                    Button("Rescan") { model.rescan() }
                    if let summary = model.rescanSummary {
                        Text(summary).settingsNote()
                    }
                    Spacer()
                    if model.reportCopied {
                        Label("Copied", systemImage: "checkmark")
                            .settingsNote()
                            .accessibilityLabel("Report copied to the clipboard")
                    }
                    Button("Copy Report") { model.copyReport() }
                        .disabled(!model.loaded)
                }
            } footer: {
                Text(
                    "The report lists app names, bundle identifiers, states and window counts, and the WindowHop and macOS versions. It never holds window titles, and nothing leaves this Mac unless you paste it."
                )
                .settingsNote()
            }
            Section {
                if !model.loaded {
                    Text("Reading the apps WindowHop tracks…").foregroundStyle(.secondary)
                } else if model.apps.isEmpty {
                    Text("No apps are tracked. WindowHop tracks apps once it has Accessibility access.")
                        .foregroundStyle(.secondary)
                    if !accessibilityGranted {
                        Button("Open Accessibility Settings…") {
                            AccessibilityPermission.openSystemSettings()
                        }
                    }
                } else {
                    ForEach(model.apps) { app in
                        DiagnosticsAppRow(app: app)
                    }
                }
            } header: {
                Text("Apps")
            } footer: {
                if !model.apps.isEmpty {
                    Text(
                        "WindowHop hears nothing from an app it gave up on, because the app did not answer while it launched, or from an app that refused, so their windows can be missing from the switcher. Rescan asks each one again."
                    )
                    .settingsNote()
                }
            }
        }
        .settingsPane()
    }
}

/// One app: its name, its observer state as words and a symbol, and its shown
/// windows; the disclosure lists why the others are kept out.
private struct DiagnosticsAppRow: View {
    let app: AppDiagnostics

    private var shownLine: String {
        if app.windowsUnknown { return String(localized: "Windows unknown") }
        return String(
            localized: "\(app.windows.shown) of \(app.windows.tracked) shown",
            comment: "Windows the switcher lists, of the windows tracked for one app.")
    }

    var body: some View {
        if app.windowsUnknown {
            // no counts to disclose
            summary
        } else {
            DisclosureGroup {
                LabeledContent("Not a window", value: app.windows.notActual.formatted())
                ForEach(WindowEligibility.ExclusionReason.allCases, id: \.self) { reason in
                    if let count = app.windows.excluded[reason] {
                        LabeledContent(reason.displayName, value: count.formatted())
                    }
                }
            } label: {
                summary
            }
        }
    }

    private var summary: some View {
        HStack {
            VStack(alignment: .leading, spacing: DesignTokens.settingsAboutTitleSpacing) {
                Text(app.displayName)
                if let bundle = app.bundleIdentifier, !bundle.isEmpty {
                    Text(bundle).settingsNote()
                }
            }
            Spacer()
            Text(shownLine).foregroundStyle(.secondary).monospacedDigit()
            // the words keep the label colour; only the symbol is tinted
            Label {
                Text(app.status.displayName)
            } icon: {
                Image(systemName: app.status.symbol).foregroundStyle(app.status.tint)
            }
        }
        // one element that says the whole row; its parts add nothing
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Text(
                "\(app.displayName), \(app.status.displayName), \(shownLine)",
                comment: "An app's name, its observer state and its shown windows."))
    }
}
