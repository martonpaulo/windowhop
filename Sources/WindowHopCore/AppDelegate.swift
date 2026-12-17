import AppKit
import Carbon.HIToolbox
import WindowHopAccessibility
import WindowHopCapture
import WindowHopKeyboard
import WindowHopKit
import WindowHopLoginItem
import WindowHopSupport
import WindowHopUI
import WindowHopUpdates

/// Application lifecycle: permission gating, engine start/stop, settings reactions,
/// and the launch/reopen surface decided by `LaunchPresentation` (reopening always
/// reaches Settings or onboarding, so hidden icons are never a dead end).
///
/// The composition root: it creates every long-lived object once and passes
/// each one to its consumers (docs/architecture.md › Composition root).
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, MainMenuActions {
    private let preferences: Preferences
    private let store: WindowStore
    private let previews: PreviewProvider
    private let tap: EventTap
    private let switcher: SwitcherController
    private let updateManager: UpdateManager
    private let settingsWindow: SettingsWindowController
    private let onboarding: PermissionOnboardingController
    private let statusItem: StatusItemController
    private var quitSignals: QuitSignals?
    private var engineRunning = false
    private var accessibilityLoss = AccessibilityLoss()
    private var menuIsRegular: Bool?

    override public init() {
        // before Preferences reads (and key-migrates) anything
        Self.copyLegacyDomainOnce()
        let preferences = Preferences()
        let previews = PreviewProvider(preferences: preferences)
        let store = WindowStore(preferences: preferences, evictPreview: { previews.evict($0) })
        let tap = EventTap()
        let system = SystemAccess.live
        let updateManager = UpdateManager(preferences: preferences)
        let settingsWindow = SettingsWindowController(
            dependencies: SettingsDependencies(
                preferences: preferences,
                restorer: SettingsDefaultsRestorer(
                    preferences: preferences,
                    applyAutomaticUpdateChecks: { updateManager.automaticallyChecksForUpdates = $0 }),
                updateManager: updateManager,
                system: system,
                // while the recorder records, the tap passes every key in `watching`,
                // so pressing an already-active chord reaches the recorder
                setShortcutRecordingActive: { tap.isRecordingShortcut = $0 },
                evictPreviews: { previews.evictAll() },
                diagnostics: DiagnosticsSource(store: store)),
            registerOwnWindow: { store.registerOwnWindow($0) })
        let onboarding = PermissionOnboardingController(accessibility: system.accessibility)
        self.preferences = preferences
        self.store = store
        self.previews = previews
        self.tap = tap
        switcher = SwitcherController(
            preferences: preferences, store: store, previews: previews,
            tap: tap, showSettings: { settingsWindow.show() })
        self.updateManager = updateManager
        self.settingsWindow = settingsWindow
        self.onboarding = onboarding
        statusItem = StatusItemController(
            preferences: preferences,
            accessibilityGranted: { AccessibilityPermission.isGranted },
            updaterAvailable: { updateManager.isAvailable },
            canCheckForUpdates: { updateManager.canCheckForUpdates },
            actions: StatusItemController.Actions(
                openAccessibilitySetup: { onboarding.show() },
                openSettings: { settingsWindow.show() },
                checkForUpdates: { updateManager.checkForUpdates() }))
        super.init()
    }

    /// Copies the settings of the old bundle identifier once (#43). Only a real
    /// bundle has a domain of its own: the bare `swift build` binary skips it, so
    /// development runs never copy the installed app's settings.
    private static func copyLegacyDomainOnce() {
        guard AppBundle.isApplication(.main), let identifier = Bundle.main.bundleIdentifier,
            identifier != LegacyDomainMigration.legacyDomainName
        else { return }
        let defaults = UserDefaults.standard
        LegacyDomainMigration.migrate(
            defaults,
            currentDomain: defaults.persistentDomain(forName: identifier) ?? [:],
            legacyDomain: defaults.persistentDomain(forName: LegacyDomainMigration.legacyDomainName),
            // the Settings window state: AppKit's frame autosave and the selected pane
            extraNames: [
                "NSWindow Frame \(SettingsWindowController.defaultFrameAutosaveName)",
                SettingsTabViewController.selectedPaneKey,
            ])
    }

    public func applicationWillFinishLaunching(_ notification: Notification) {
        applyActivationPolicy()
    }

    /// The Dock icon setting decides regular vs accessory; the main menu is
    /// rebuilt only when that value actually changes, not on every
    /// unrelated settings write.
    private func applyActivationPolicy() {
        let isRegular = preferences.showDockIcon
        NSApp.setActivationPolicy(isRegular ? .regular : .accessory)
        guard isRegular != menuIsRegular else { return }
        menuIsRegular = isRegular
        // agent apps have no nib-provided menu; without one, standard key
        // equivalents (⌘W to close Settings, ⌘Q, ⌘, and text editing) don't work
        let built = MainMenuBuilder.make(isRegular: isRegular)
        NSApp.mainMenu = built.menu
        NSApp.windowsMenu = built.windowsMenu
        NSApp.servicesMenu = built.servicesMenu
        NSApp.helpMenu = built.helpMenu
    }

    @objc public func openAboutFromMenu(_ sender: Any?) {
        settingsWindow.showAbout()
    }

    @objc public func openSettingsFromMenu(_ sender: Any?) {
        settingsWindow.show()
    }

    @objc public func reportIssue(_ sender: Any?) {
        NSWorkspace.shared.open(
            ProjectLinks.issueReport(
                for: AppVersion.main, macOS: ProcessInfo.processInfo.operatingSystemVersion))
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        let trigger: LaunchPresentation.Trigger =
            isLoginItemLaunch() ? .loginItemLaunch : .normalLaunch
        // read before completeFirstLaunchIfNeeded() marks the first run done
        let isFirstRun = !preferences.firstLaunchCompleted
        ShortcutFormatter.keyLabels = KeyboardLayout.current
        BackgroundWork.start()
        switcher.wire()
        statusItem.apply()
        updateManager.startIfBundled()
        observeSystemEvents()
        quitOnSignals()

        let granted = AccessibilityPermission.isGranted
        if granted {
            startEngine()
            completeFirstLaunchIfNeeded()
        }
        present(trigger: trigger, granted: granted, isFirstRun: isFirstRun)
    }

    /// Opening the app again (Finder, Spotlight, Dock) is the route back when both
    /// icons are hidden: Settings, or onboarding while Accessibility is missing.
    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        present(
            trigger: .reopen, granted: AccessibilityPermission.isGranted,
            isFirstRun: !preferences.firstLaunchCompleted)
        return false
    }

    private func present(trigger: LaunchPresentation.Trigger, granted: Bool, isFirstRun: Bool) {
        let presentation = LaunchPresentation.decide(
            trigger: trigger,
            permissionGranted: granted,
            isFirstRun: isFirstRun,
            menuBarItemVisible: preferences.showMenuBarItem,
            dockIconVisible: preferences.showDockIcon)
        switch presentation {
        case .none:
            break
        case .settings:
            settingsWindow.show()
        case .onboarding:
            showOnboarding()
        }
    }

    /// How long a quit waits for a capture that runs. One takes about 0.1 s.
    private nonisolated static let quitLimit: TimeInterval = 1

    /// Lets the captures that run end first (`CaptureBudget.close`).
    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        var reply: NSApplication.TerminateReply?
        func finish() {
            guard reply != .terminateNow else { return }
            let isWaiting = reply == .terminateLater
            reply = .terminateNow
            if isWaiting { sender.reply(toApplicationShouldTerminate: true) }
        }
        previews.finishCaptures(finish)
        guard reply == nil else { return .terminateNow }
        reply = .terminateLater
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.quitLimit) { finish() }
        return .terminateLater
    }

    /// A signal quits like the Quit command; if main cannot, the process still ends.
    private func quitOnSignals() {
        let queue = DispatchQueue(label: "windowhop.signals")
        quitSignals = QuitSignals(queue: queue) {
            DispatchQueue.main.async { NSApp.terminate(nil) }
            queue.asyncAfter(deadline: .now() + 2 * Self.quitLimit) { exit(0) }
        }
    }

    public func applicationWillTerminate(_ notification: Notification) {
        // nothing system-wide to restore: WindowHop never modifies the native switcher
        tap.stop()
    }

    // MARK: - Engine

    private func startEngine() {
        guard !engineRunning else { return }
        engineRunning = true
        store.start()
        applyConfiguration()
    }

    private func stopEngine() {
        guard engineRunning else { return }
        engineRunning = false
        switcher.applyConfiguration(enabled: false, granted: false)
        store.stop()
    }

    private func applyConfiguration() {
        switcher.applyConfiguration(
            enabled: preferences.switcherEnabled && engineRunning,
            granted: AccessibilityPermission.isGranted)
    }

    // MARK: - Observers

    private func observeSystemEvents() {
        // settings changes (from the Settings window or the menu bar item)
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.applyActivationPolicy()
                self.statusItem.apply()
                self.applyConfiguration()
            }
        }
        NotificationCenter.default.addObserver(
            forName: Preferences.windowFiltersDidChange,
            object: preferences,
            queue: .main
        ) { [store] _ in
            MainActor.assumeIsolated { store.windowFiltersChanged() }
        }
        // permission granted or revoked while running
        AccessibilityPermission.observeChanges { [weak self] granted in
            self?.accessibilityAnswered(granted)
        }
        // macOS can silently disable event taps across sleep/wake and session
        // switches, and refuse one for a moment; each of these events asks again
        let workspace = NSWorkspace.shared.notificationCenter
        let restoring: [(NotificationCenter, Notification.Name)] = [
            (workspace, NSWorkspace.didWakeNotification),
            (workspace, NSWorkspace.screensDidWakeNotification),
            (workspace, NSWorkspace.sessionDidBecomeActiveNotification),
            (workspace, NSWorkspace.didActivateApplicationNotification),
            (DistributedNotificationCenter.default(), SessionMonitor.screenUnlockedNotification),
        ]
        for (center, name) in restoring {
            center.addObserver(forName: name, object: nil, queue: .main) { [switcher] _ in
                MainActor.assumeIsolated { switcher.restoreTap() }
            }
        }
    }

    private func accessibilityAnswered(_ granted: Bool) {
        switch accessibilityLoss.review(isGranted: granted, now: ProcessInfo.processInfo.systemUptime) {
        case .start:
            onboarding.close()
            startEngine()
            completeFirstLaunchIfNeeded()
        case .stop(let delay):
            // never partially intercept the shortcut without permission
            stopEngine()
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.accessibilityAnswered(AccessibilityPermission.isGranted)
            }
        case .askThePerson:
            stopEngine()
            showOnboarding()
        }
        // the menu bar item shows the permission state
        statusItem.apply()
    }

    private func showOnboarding() {
        onboarding.onGranted = { [weak self] in
            guard let self else { return }
            self.startEngine()
            self.completeFirstLaunchIfNeeded()
            settingsWindow.show()
        }
        onboarding.show()
    }

    /// Registers the login item only when the launch-at-login intent is on
    /// (the default is off, see `Preferences.Defaults`) and it can actually be
    /// configured (requires running from a real .app bundle). An existing
    /// registration, including one awaiting approval, is left as it is.
    private func completeFirstLaunchIfNeeded() {
        guard !preferences.firstLaunchCompleted else { return }
        preferences.firstLaunchCompleted = true
        if preferences.launchAtLogin, LoginItem.status == .disabled {
            if LoginItem.set(true).failed {
                preferences.launchAtLogin = false
            }
        }
    }

    private func isLoginItemLaunch() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
            event.eventID == kAEOpenApplication
        else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
            == keyAELaunchedAsLogInItem
    }
}
