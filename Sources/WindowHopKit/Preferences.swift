import Foundation
import Observation

/// The three switcher presentations (`docs/patterns.md`, "Appearance is bounded").
/// App Icons is the default and never needs Screen Recording permission;
/// Window Previews shows live window snapshots; List shows one row per window
/// with a small icon and the title on one line, and needs no permission
/// either (#147). Other appearance options are bounded values
/// (`PointSetting`), never themes.
public enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case appIcons
    case windowPreviews
    case list

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .appIcons: return String(localized: "App Icons")
        case .windowPreviews: return String(localized: "Window Previews")
        case .list: return String(localized: "List")
        }
    }

    /// Whether this style shows window snapshots, so it captures windows and
    /// needs Screen Recording. The one rule the provider, the panel's
    /// permission button and Settings read (#147).
    public var capturesWindowPreviews: Bool { self == .windowPreviews }

    /// Whether the switcher lays this style out as one column of rows (#147).
    public var usesListLayout: Bool { self == .list }

    /// Whether pausing on a tile can open the expanded preview. The one rule
    /// shared by Settings (which disables the delay picker otherwise) and the
    /// runtime guards that schedule, capture and present the expansion.
    public var supportsExpandedPreview: Bool { self == .windowPreviews }
}

/// User-facing dwell presets for expanding the targeted window inside
/// WindowHop. The external window is never activated by this preview.
public enum ExpandedPreviewDelay: String, CaseIterable, Identifiable, Sendable {
    case off
    case oneSecond
    case twoSeconds
    case threeSeconds
    case fiveSeconds

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: return String(localized: "Off")
        case .oneSecond: return String(localized: "1 second")
        case .twoSeconds: return String(localized: "2 seconds")
        case .threeSeconds: return String(localized: "3 seconds")
        case .fiveSeconds: return String(localized: "5 seconds")
        }
    }

    public var duration: TimeInterval? {
        switch self {
        case .off: return nil
        case .oneSecond: return 1
        case .twoSeconds: return 2
        case .threeSeconds: return 3
        case .fiveSeconds: return 5
        }
    }
}

/// How long a held switcher session waits before drawing its panel, so a quick
/// press-and-release switches windows without flashing the switcher. Ported
/// from AltTab's `windowDisplayDelay` (see UPSTREAM.md), as presets.
public enum SwitcherRevealDelay: String, CaseIterable, Identifiable, Sendable {
    case off
    case milliseconds100
    case milliseconds150
    case milliseconds200
    case milliseconds300
    case milliseconds500

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: return String(localized: "Off")
        case .milliseconds100: return String(localized: "100 ms")
        case .milliseconds150: return String(localized: "150 ms")
        case .milliseconds200: return String(localized: "200 ms")
        case .milliseconds300: return String(localized: "300 ms")
        case .milliseconds500: return String(localized: "500 ms")
        }
    }

    public var duration: TimeInterval? {
        switch self {
        case .off: return nil
        case .milliseconds100: return 0.1
        case .milliseconds150: return 0.15
        case .milliseconds200: return 0.2
        case .milliseconds300: return 0.3
        case .milliseconds500: return 0.5
        }
    }

    /// The wait before revealing a session that has just entered `phase`, or
    /// nil to reveal immediately. Only held sessions wait: a sticky session was
    /// asked for explicitly and has no quick-tap case to protect.
    public func delay(for phase: SwitcherState.Phase) -> TimeInterval? {
        phase == .held ? duration : nil
    }
}

/// All WindowHop settings with their defaults. This observable model is the
/// single runtime source of truth; UserDefaults is only its persistence layer.
/// There is no shared instance: `AppDelegate` creates the one the app uses and
/// passes it to every consumer, and tests and the debug harness create their
/// own over a separate `UserDefaults` suite.
@MainActor
@Observable
public final class Preferences {
    /// In-process only, never persisted, so it needs no identifier prefix.
    public static let windowFiltersDidChange = Notification.Name(
        "Preferences.windowFiltersDidChange")

    /// Every persisted setting's `UserDefaults` name. WindowHop-owned names are
    /// versioned (`<name>.v1`): a later change of a value's shape moves to `.v2`
    /// with its own tested migration instead of reinterpreting stored data.
    /// `PreferencesKeyMigration` moved the unversioned names once (#111).
    public enum Key: String, CaseIterable, Sendable {
        case switcherEnabled = "switcherEnabled.v1"
        case launchAtLogin = "launchAtLogin.v1"
        case shortcut = "shortcut.v1"
        case persistentShortcut = "persistentShortcut.v1"
        /// Added after schema 1, so it has no unversioned name to migrate.
        case currentAppShortcut = "currentAppShortcut.v1"
        /// Added after schema 1, so they have no unversioned names to migrate (#192).
        case appTabsEnabled = "appTabsEnabled.v1"
        case appTabsShortcut = "appTabsShortcut.v1"
        case appearanceMode = "appearanceMode.v1"
        /// Kept only to migrate 1.1.2 dwell presets; never versioned.
        case navigationPreviewDelay
        case expandedPreviewDelay = "expandedPreviewDelay.v1"
        case switcherRevealDelay = "switcherRevealDelay.v1"
        case switcherDisplayPlacement = "switcherDisplayPlacement.v1"
        /// The persistent UUID of the display chosen for `.specificDisplay`.
        case switcherDisplayID = "switcherDisplayID.v1"
        case includeOtherSpaces = "includeOtherSpaces.v1"
        case includeOtherDisplays = "includeOtherDisplays.v1"
        case includeMinimizedWindows = "includeMinimizedWindows.v1"
        case includeHiddenApplicationWindows = "includeHiddenApplicationWindows.v1"
        case includePictureInPictureWindows = "includePictureInPictureWindows.v1"
        case showTabCounts = "showTabCounts.v1"
        /// Added after schema 1, so it has no unversioned name to migrate.
        case panelPadding = "panelPadding.v1"
        case thumbnailWidth = "thumbnailWidth.v1"
        /// Added after schema 1, so it has no unversioned name to migrate.
        case iconSize = "iconSize.v1"
        /// Added after schema 1, so it has no unversioned name to migrate.
        case titleTruncation = "titleTruncation.v1"
        /// Added after schema 1, so it has no unversioned name to migrate.
        case previewScaling = "previewScaling.v1"
        /// Added after schema 1, so it has no unversioned name to migrate.
        case previewBadgePlacement = "previewBadgePlacement.v1"
        /// Added after schema 1, so it has no unversioned name to migrate.
        case previewBadgeSize = "previewBadgeSize.v1"
        case showMenuBarItem = "showMenuBarItem.v1"
        case showDockIcon = "showDockIcon.v1"
        /// Sparkle's own name, which it reads and writes; never versioned.
        case automaticUpdateChecks = "SUEnableAutomaticChecks"
        case firstLaunchCompleted = "firstLaunchCompleted.v1"
    }

    /// The only source for product defaults. Views, registration, migration,
    /// Restore Defaults, and tests consume these values instead of restating them.
    public enum Defaults {
        public static let switcherEnabled = true
        public static let launchAtLogin = false
        public static let shortcut = ShortcutSpec.commandTab
        public static let persistentShortcut: PersistentShortcut? = .optionTab
        /// Taken over while WindowHop runs; left unassigned when the Open
        /// WindowHop chord already uses it (Decided on #138).
        public static let currentAppShortcut: CurrentAppShortcut? = .commandGrave
        /// The tabs list is opt-in, and no chord is taken until one is recorded (#192).
        public static let appTabsEnabled = false
        public static let appTabsShortcut: PersistentShortcut? = nil
        public static let appearanceMode = AppearanceMode.appIcons
        public static let expandedPreviewDelay = ExpandedPreviewDelay.threeSeconds
        /// The native ⌘Tab delay, measured for #168; 100 ms before 2.6.0.
        public static let switcherRevealDelay = SwitcherRevealDelay.milliseconds150
        public static let switcherDisplayPlacement = SwitcherDisplayPlacement.allDisplays
        public static let switcherDisplayID: String? = nil
        public static let includeOtherSpaces = true
        public static let includeOtherDisplays = true
        public static let includeMinimizedWindows = false
        public static let includeHiddenApplicationWindows = false
        public static let includePictureInPictureWindows = false
        public static let showTabCounts = false
        /// Points, within `PointSetting.panelPadding`.
        public static let panelPadding: Double = 16
        /// Points, within `PointSetting.thumbnailWidth`: today's canvas, so an
        /// existing install sees no change (#140).
        public static let thumbnailWidth: Double = 188
        /// Points, within `PointSetting.iconSize`: today's Large icon, so an
        /// existing install sees no change (#145).
        public static let iconSize: Double = 88
        /// Today's rendering: titles are cut at the end (#144).
        public static let titleTruncation = TitleTruncation.end
        /// Today's rendering: snapshots cover their canvas (#127, #146).
        public static let previewScaling = PreviewScaling.fill
        /// Today's corner anchor (#141).
        public static let previewBadgePlacement = PreviewBadgePlacement.bottomRight
        /// Points at the default thumbnail width, within
        /// `PointSetting.previewBadgeSize`: today's badge (#141).
        public static let previewBadgeSize: Double = 48
        public static let showMenuBarItem = false
        public static let showDockIcon = false
        public static let automaticUpdateChecks = true
        public static let firstLaunchCompleted = false
    }

    /// Every user-configurable preference. Restore Defaults iterates this
    /// closed contract; the regression test compares it with every non-internal
    /// key so a future preference cannot silently miss reset integration.
    /// `launchAtLogin` is configurable but deliberately absent: it mirrors a
    /// macOS login-item registration, and reset never changes system state.
    public static let configurableKeys: Set<Key> = [
        .switcherEnabled,
        .shortcut,
        .persistentShortcut,
        .currentAppShortcut,
        .appTabsEnabled,
        .appTabsShortcut,
        .appearanceMode,
        .expandedPreviewDelay,
        .switcherRevealDelay,
        .switcherDisplayPlacement,
        .switcherDisplayID,
        .includeOtherSpaces,
        .includeOtherDisplays,
        .includeMinimizedWindows,
        .includeHiddenApplicationWindows,
        .includePictureInPictureWindows,
        .showTabCounts,
        .panelPadding,
        .thumbnailWidth,
        .iconSize,
        .titleTruncation,
        .previewScaling,
        .previewBadgePlacement,
        .previewBadgeSize,
        .showMenuBarItem,
        .showDockIcon,
        .automaticUpdateChecks,
    ]

    public static let defaultValues: [String: Any] = [
        Key.switcherEnabled.rawValue: Defaults.switcherEnabled,
        Key.launchAtLogin.rawValue: Defaults.launchAtLogin,
        Key.shortcut.rawValue: Defaults.shortcut.rawValue,
        Key.persistentShortcut.rawValue: Defaults.persistentShortcut?.encoded ?? "",
        Key.currentAppShortcut.rawValue: Defaults.currentAppShortcut?.rawValue ?? "",
        Key.appTabsEnabled.rawValue: Defaults.appTabsEnabled,
        Key.appTabsShortcut.rawValue: Defaults.appTabsShortcut?.encoded ?? "",
        Key.appearanceMode.rawValue: Defaults.appearanceMode.rawValue,
        Key.expandedPreviewDelay.rawValue: Defaults.expandedPreviewDelay.rawValue,
        Key.switcherRevealDelay.rawValue: Defaults.switcherRevealDelay.rawValue,
        Key.switcherDisplayPlacement.rawValue: Defaults.switcherDisplayPlacement.rawValue,
        // an absent chosen display is the empty string, matching persistentShortcut:
        // the registration domain cannot hold nil
        Key.switcherDisplayID.rawValue: Defaults.switcherDisplayID ?? "",
        Key.includeOtherSpaces.rawValue: Defaults.includeOtherSpaces,
        Key.includeOtherDisplays.rawValue: Defaults.includeOtherDisplays,
        Key.includeMinimizedWindows.rawValue: Defaults.includeMinimizedWindows,
        Key.includeHiddenApplicationWindows.rawValue: Defaults.includeHiddenApplicationWindows,
        Key.includePictureInPictureWindows.rawValue: Defaults.includePictureInPictureWindows,
        Key.showTabCounts.rawValue: Defaults.showTabCounts,
        Key.panelPadding.rawValue: Defaults.panelPadding,
        Key.thumbnailWidth.rawValue: Defaults.thumbnailWidth,
        Key.iconSize.rawValue: Defaults.iconSize,
        Key.titleTruncation.rawValue: Defaults.titleTruncation.rawValue,
        Key.previewScaling.rawValue: Defaults.previewScaling.rawValue,
        Key.previewBadgePlacement.rawValue: Defaults.previewBadgePlacement.rawValue,
        Key.previewBadgeSize.rawValue: Defaults.previewBadgeSize,
        Key.showMenuBarItem.rawValue: Defaults.showMenuBarItem,
        Key.showDockIcon.rawValue: Defaults.showDockIcon,
        Key.automaticUpdateChecks.rawValue: Defaults.automaticUpdateChecks,
        Key.firstLaunchCompleted.rawValue: Defaults.firstLaunchCompleted,
    ]

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var isRestoringDefaults = false

    public var switcherEnabled: Bool {
        didSet { defaults.set(switcherEnabled, forKey: Key.switcherEnabled.rawValue) }
    }

    public var launchAtLogin: Bool {
        didSet { defaults.set(launchAtLogin, forKey: Key.launchAtLogin.rawValue) }
    }

    public var shortcut: ShortcutSpec {
        didSet { defaults.set(shortcut.rawValue, forKey: Key.shortcut.rawValue) }
    }

    /// nil when the user explicitly leaves Open WindowHop unassigned.
    public var persistentShortcut: PersistentShortcut? {
        didSet { defaults.set(persistentShortcut?.encoded ?? "", forKey: Key.persistentShortcut.rawValue) }
    }

    /// The "Switch windows of the current app" trigger; nil when it is Off,
    /// and then native ⌘` works as in macOS.
    public var currentAppShortcut: CurrentAppShortcut? {
        didSet {
            defaults.set(currentAppShortcut?.rawValue ?? "", forKey: Key.currentAppShortcut.rawValue)
        }
    }

    /// Whether the tabs list exists at all (#192). Off takes no key.
    public var appTabsEnabled: Bool {
        didSet { defaults.set(appTabsEnabled, forKey: Key.appTabsEnabled.rawValue) }
    }

    /// The recorded chord of the tabs list; nil until the user records one.
    public var appTabsShortcut: PersistentShortcut? {
        didSet { defaults.set(appTabsShortcut?.encoded ?? "", forKey: Key.appTabsShortcut.rawValue) }
    }

    /// The chord that opens the tabs list now, or nil while it is off.
    public var activeAppTabsShortcut: PersistentShortcut? { appTabsEnabled ? appTabsShortcut : nil }

    public var appearanceMode: AppearanceMode {
        didSet { defaults.set(appearanceMode.rawValue, forKey: Key.appearanceMode.rawValue) }
    }

    public var expandedPreviewDelay: ExpandedPreviewDelay {
        didSet {
            defaults.set(
                expandedPreviewDelay.rawValue,
                forKey: Key.expandedPreviewDelay.rawValue)
        }
    }

    public var switcherRevealDelay: SwitcherRevealDelay {
        didSet {
            defaults.set(
                switcherRevealDelay.rawValue,
                forKey: Key.switcherRevealDelay.rawValue)
        }
    }

    public var switcherDisplayPlacement: SwitcherDisplayPlacement {
        didSet {
            defaults.set(
                switcherDisplayPlacement.rawValue,
                forKey: Key.switcherDisplayPlacement.rawValue)
        }
    }

    /// nil when no specific display has been chosen. A chosen display that is
    /// currently disconnected keeps its id here, so unplugging a monitor never
    /// destroys the choice.
    public var switcherDisplayID: String? {
        didSet {
            defaults.set(switcherDisplayID ?? "", forKey: Key.switcherDisplayID.rawValue)
        }
    }

    public var includeOtherSpaces: Bool {
        didSet {
            defaults.set(includeOtherSpaces, forKey: Key.includeOtherSpaces.rawValue)
            notifyWindowFiltersChanged()
        }
    }

    public var includeOtherDisplays: Bool {
        didSet {
            defaults.set(includeOtherDisplays, forKey: Key.includeOtherDisplays.rawValue)
            notifyWindowFiltersChanged()
        }
    }

    public var includeMinimizedWindows: Bool {
        didSet {
            defaults.set(
                includeMinimizedWindows,
                forKey: Key.includeMinimizedWindows.rawValue)
            notifyWindowFiltersChanged()
        }
    }

    public var includeHiddenApplicationWindows: Bool {
        didSet {
            defaults.set(
                includeHiddenApplicationWindows,
                forKey: Key.includeHiddenApplicationWindows.rawValue)
            notifyWindowFiltersChanged()
        }
    }

    public var includePictureInPictureWindows: Bool {
        didSet {
            defaults.set(
                includePictureInPictureWindows,
                forKey: Key.includePictureInPictureWindows.rawValue)
            notifyWindowFiltersChanged()
        }
    }

    public var showTabCounts: Bool {
        didSet { defaults.set(showTabCounts, forKey: Key.showTabCounts.rawValue) }
    }

    /// The stored value is always inside `PointSetting.panelPadding`: the
    /// public setter clamps before it stores, so no `didSet` reassigns itself.
    private var storedPanelPadding: Double

    /// The panel's outer inset in points, equal on all four sides (#142).
    public var panelPadding: Double {
        get { storedPanelPadding }
        set { storedPanelPadding = storePoint(newValue, .panelPadding, .panelPadding, fallback: Defaults.panelPadding) }
    }

    /// Always inside `PointSetting.thumbnailWidth`, as `storedPanelPadding`.
    private var storedThumbnailWidth: Double

    /// The Window Previews canvas width in points (#140). App Icons ignores it.
    public var thumbnailWidth: Double {
        get { storedThumbnailWidth }
        set {
            storedThumbnailWidth = storePoint(
                newValue, .thumbnailWidth, .thumbnailWidth, fallback: Defaults.thumbnailWidth)
        }
    }

    /// Always inside `PointSetting.iconSize`, as `storedPanelPadding`.
    private var storedIconSize: Double

    /// The App Icons icon in points (#145). Window Previews ignores it.
    public var iconSize: Double {
        get { storedIconSize }
        set { storedIconSize = storePoint(newValue, .iconSize, .iconSize, fallback: Defaults.iconSize) }
    }

    /// Where a long title in a tile or the expanded preview gives way (#144).
    public var titleTruncation: TitleTruncation {
        didSet { defaults.set(titleTruncation.rawValue, forKey: Key.titleTruncation.rawValue) }
    }

    /// How a Window Previews tile draws its snapshot (#146).
    public var previewScaling: PreviewScaling {
        didSet { defaults.set(previewScaling.rawValue, forKey: Key.previewScaling.rawValue) }
    }

    /// Where the Window Previews app badge sits (#141).
    public var previewBadgePlacement: PreviewBadgePlacement {
        didSet {
            defaults.set(previewBadgePlacement.rawValue, forKey: Key.previewBadgePlacement.rawValue)
        }
    }

    /// Always inside `PointSetting.previewBadgeSize`, as `storedPanelPadding`.
    private var storedPreviewBadgeSize: Double

    /// The Window Previews app badge in points at the default thumbnail width;
    /// `PreviewBadgeLayout` scales it (#141).
    public var previewBadgeSize: Double {
        get { storedPreviewBadgeSize }
        set {
            storedPreviewBadgeSize = storePoint(
                newValue, .previewBadgeSize, .previewBadgeSize, fallback: Defaults.previewBadgeSize)
        }
    }

    /// `value` clamped into `setting`, stored under `key` and returned, for a
    /// length setter to keep: the setters clamp before they store, so no
    /// `didSet` reassigns itself.
    private func storePoint(_ value: Double, _ key: Key, _ setting: PointSetting, fallback: Double) -> Double {
        let clamped = setting.clamped(value, fallback: fallback)
        defaults.set(clamped, forKey: key.rawValue)
        return clamped
    }

    /// Both badge settings, as the tile and the expanded preview read them.
    public var previewBadgeStyle: PreviewBadgeStyle {
        PreviewBadgeStyle(placement: previewBadgePlacement, size: previewBadgeSize)
    }

    public var showMenuBarItem: Bool {
        didSet { defaults.set(showMenuBarItem, forKey: Key.showMenuBarItem.rawValue) }
    }

    public var showDockIcon: Bool {
        didSet { defaults.set(showDockIcon, forKey: Key.showDockIcon.rawValue) }
    }

    public var automaticUpdateChecks: Bool {
        didSet {
            defaults.set(
                automaticUpdateChecks,
                forKey: Key.automaticUpdateChecks.rawValue)
        }
    }

    public var firstLaunchCompleted: Bool {
        didSet { defaults.set(firstLaunchCompleted, forKey: Key.firstLaunchCompleted.rawValue) }
    }

    /// Where Settings keeps its last pane. No setting: Restore Defaults leaves it.
    public static let settingsPaneKey = "settingsSelectedPaneIdentifier"

    /// The stable identifier of the pane that Settings showed last. It lives with the
    /// settings, so the debug harness and the tests never touch the person's own (#205).
    public var settingsPaneIdentifier: String? {
        get { defaults.string(forKey: Self.settingsPaneKey) }
        set { defaults.set(newValue, forKey: Self.settingsPaneKey) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // before anything reads a key: move the unversioned names once
        PreferencesKeyMigration.migrate(defaults)
        // Registration defaults are not persisted. Capture whether the user
        // explicitly cleared or customized Open WindowHop before registering
        // the new 1.3.1 default so upgrades never overwrite that choice.
        let storedPersistentShortcut = defaults.object(
            forKey: Key.persistentShortcut.rawValue)
        let storedCurrentAppShortcut = defaults.object(
            forKey: Key.currentAppShortcut.rawValue)
        Self.migrateLaunchAtLoginDefault(in: defaults)
        defaults.register(defaults: Preferences.defaultValues)
        switcherEnabled = Self.bool(
            defaults, .switcherEnabled, fallback: Defaults.switcherEnabled)
        launchAtLogin = Self.bool(
            defaults, .launchAtLogin, fallback: Defaults.launchAtLogin)
        let loadedShortcut =
            ShortcutSpec(rawValue: Self.string(defaults, .shortcut) ?? "")
            ?? Defaults.shortcut
        shortcut = loadedShortcut
        let resolvedPersistentShortcut = Self.persistentShortcut(
            from: storedPersistentShortcut)
        let validPersistentShortcut = resolvedPersistentShortcut.flatMap {
            $0.validate(against: loadedShortcut) == nil ? $0 : nil
        }
        persistentShortcut = validPersistentShortcut
        if resolvedPersistentShortcut != nil, validPersistentShortcut == nil {
            // The same rule the Settings picker applies when the switcher
            // shortcut changes: a chord the tap would read as the held trigger
            // can never fire, so it loads unassigned. Storing "" keeps it so on
            // later launches, as the picker does; observers do not run in init.
            defaults.set("", forKey: Key.persistentShortcut.rawValue)
        }
        // Open WindowHop resolved first, so an existing chord on the same key
        // is kept and the current-app shortcut loads Off instead (#138).
        let resolvedCurrentAppShortcut = Self.currentAppShortcut(from: storedCurrentAppShortcut)
        let currentAppConflicts =
            resolvedCurrentAppShortcut != nil
            && validPersistentShortcut?.validate(
                against: loadedShortcut, currentApp: resolvedCurrentAppShortcut)
                == .conflictsWithCurrentAppShortcut
        currentAppShortcut = currentAppConflicts ? nil : resolvedCurrentAppShortcut
        if currentAppConflicts {
            // stored, so a later change of Open WindowHop never assigns the
            // chord without the user choosing it
            defaults.set("", forKey: Key.currentAppShortcut.rawValue)
        }
        appTabsEnabled = Self.bool(defaults, .appTabsEnabled, fallback: Defaults.appTabsEnabled)
        // Resolved last, so it never takes a chord from an existing shortcut: a
        // stored one that another shortcut holds loads unassigned, as above.
        let storedAppTabsShortcut = Self.string(defaults, .appTabsShortcut).flatMap(PersistentShortcut.init(encoded:))
        let appTabsConflicts =
            storedAppTabsShortcut?.validate(
                against: loadedShortcut, currentApp: currentAppConflicts ? nil : resolvedCurrentAppShortcut,
                other: .openWindowHop(validPersistentShortcut)) != nil
        appTabsShortcut = appTabsConflicts ? nil : storedAppTabsShortcut
        if appTabsConflicts {
            defaults.set("", forKey: Key.appTabsShortcut.rawValue)
        }
        appearanceMode =
            AppearanceMode(
                rawValue: Self.string(defaults, .appearanceMode) ?? "")
            ?? Defaults.appearanceMode
        let restoredExpandedPreviewDelay = Self.expandedPreviewDelay(from: defaults)
        expandedPreviewDelay = restoredExpandedPreviewDelay
        defaults.set(
            restoredExpandedPreviewDelay.rawValue,
            forKey: Key.expandedPreviewDelay.rawValue)
        switcherRevealDelay =
            SwitcherRevealDelay(
                rawValue: Self.string(defaults, .switcherRevealDelay) ?? "")
            ?? Defaults.switcherRevealDelay
        switcherDisplayPlacement =
            SwitcherDisplayPlacement(
                rawValue: Self.string(defaults, .switcherDisplayPlacement) ?? "")
            ?? Defaults.switcherDisplayPlacement
        switcherDisplayID = Self.optionalString(defaults, .switcherDisplayID)
        includeOtherSpaces = Self.bool(
            defaults, .includeOtherSpaces, fallback: Defaults.includeOtherSpaces)
        includeOtherDisplays = Self.bool(
            defaults, .includeOtherDisplays, fallback: Defaults.includeOtherDisplays)
        includeMinimizedWindows = Self.bool(
            defaults, .includeMinimizedWindows,
            fallback: Defaults.includeMinimizedWindows)
        includeHiddenApplicationWindows = Self.bool(
            defaults, .includeHiddenApplicationWindows,
            fallback: Defaults.includeHiddenApplicationWindows)
        includePictureInPictureWindows = Self.bool(
            defaults, .includePictureInPictureWindows,
            fallback: Defaults.includePictureInPictureWindows)
        showTabCounts = Self.bool(
            defaults, .showTabCounts, fallback: Defaults.showTabCounts)
        storedPanelPadding = Self.point(
            defaults, .panelPadding, PointSetting.panelPadding, fallback: Defaults.panelPadding)
        storedThumbnailWidth = Self.point(
            defaults, .thumbnailWidth, PointSetting.thumbnailWidth,
            fallback: Defaults.thumbnailWidth)
        storedIconSize = Self.point(
            defaults, .iconSize, PointSetting.iconSize, fallback: Defaults.iconSize)
        titleTruncation = Self.option(defaults, .titleTruncation, fallback: Defaults.titleTruncation)
        previewScaling = Self.option(defaults, .previewScaling, fallback: Defaults.previewScaling)
        previewBadgePlacement = Self.option(defaults, .previewBadgePlacement, fallback: Defaults.previewBadgePlacement)
        let badgeSize = PointSetting.previewBadgeSize
        storedPreviewBadgeSize = Self.point(defaults, .previewBadgeSize, badgeSize, fallback: Defaults.previewBadgeSize)
        showMenuBarItem = Self.bool(
            defaults, .showMenuBarItem, fallback: Defaults.showMenuBarItem)
        showDockIcon = Self.bool(
            defaults, .showDockIcon, fallback: Defaults.showDockIcon)
        automaticUpdateChecks = Self.bool(
            defaults, .automaticUpdateChecks,
            fallback: Defaults.automaticUpdateChecks)
        firstLaunchCompleted = Self.bool(
            defaults, .firstLaunchCompleted,
            fallback: Defaults.firstLaunchCompleted)
    }

    private static func bool(_ defaults: UserDefaults, _ key: Key, fallback: Bool) -> Bool {
        guard let value = defaults.object(forKey: key.rawValue) else { return fallback }
        return value as? Bool ?? fallback
    }

    private static func string(_ defaults: UserDefaults, _ key: Key) -> String? {
        defaults.object(forKey: key.rawValue) as? String
    }

    /// A stored raw value as its option; a missing or unknown one is `fallback`.
    private static func option<Option: RawRepresentable>(
        _ defaults: UserDefaults, _ key: Key, fallback: Option
    ) -> Option where Option.RawValue == String {
        string(defaults, key).flatMap { Option(rawValue: $0) } ?? fallback
    }

    /// An empty stored string means "no value", matching how the registration
    /// domain has to represent nil.
    private static func optionalString(_ defaults: UserDefaults, _ key: Key) -> String? {
        guard let value = string(defaults, key), !value.isEmpty else { return nil }
        return value
    }

    /// Launch at login defaulted to on until the default became off. The value
    /// is stored only when the user toggles it, so an installation that
    /// completed its first launch without a stored value accepted the old
    /// default: persist that on before the new default is registered. New
    /// installations have neither key and take the new default; a stored
    /// choice is never changed.
    private static func migrateLaunchAtLoginDefault(in defaults: UserDefaults) {
        guard defaults.object(forKey: Key.launchAtLogin.rawValue) == nil,
            defaults.object(forKey: Key.firstLaunchCompleted.rawValue) as? Bool == true
        else { return }
        defaults.set(true, forKey: Key.launchAtLogin.rawValue)
    }

    private static func persistentShortcut(from storedValue: Any?) -> PersistentShortcut? {
        // Missing means this installation has never chosen a value and receives
        // the new default. An explicitly stored empty string means the user
        // deliberately cleared the shortcut and must remain unassigned.
        guard let storedValue else { return Defaults.persistentShortcut }
        guard let encoded = storedValue as? String else { return Defaults.persistentShortcut }
        guard !encoded.isEmpty else { return nil }
        return PersistentShortcut(encoded: encoded) ?? Defaults.persistentShortcut
    }

    /// A missing or unknown value takes the default; an empty string is Off.
    private static func currentAppShortcut(from storedValue: Any?) -> CurrentAppShortcut? {
        guard let raw = storedValue as? String else { return Defaults.currentAppShortcut }
        guard !raw.isEmpty else { return nil }
        return CurrentAppShortcut(rawValue: raw) ?? Defaults.currentAppShortcut
    }

    /// A stored point value, clamped into its bounds. A value outside them is
    /// written back clamped, so later launches read it unchanged; a value that
    /// is not a finite number takes the default.
    private static func point(
        _ defaults: UserDefaults, _ key: Key, _ setting: PointSetting, fallback: Double
    ) -> Double {
        guard let stored = PointSetting.storedLength(defaults.object(forKey: key.rawValue))
        else { return fallback }
        let clamped = setting.clamped(stored, fallback: fallback)
        if clamped != stored {
            defaults.set(clamped, forKey: key.rawValue)
        }
        return clamped
    }

    /// Migrates the 1.1.2 temporary-activation presets to the closest expanded
    /// preview delay. Invalid values use the documented three-second default.
    private static func expandedPreviewDelay(from defaults: UserDefaults) -> ExpandedPreviewDelay {
        if let legacy = string(defaults, .navigationPreviewDelay) {
            defaults.removeObject(forKey: Key.navigationPreviewDelay.rawValue)
            switch legacy {
            case "off": return .off
            case "short": return .oneSecond
            case "long": return .fiveSeconds
            case "standard": return .threeSeconds
            default: return Defaults.expandedPreviewDelay
            }
        }
        if let raw = string(defaults, .expandedPreviewDelay),
            let delay = ExpandedPreviewDelay(rawValue: raw)
        {
            return delay
        }
        return Defaults.expandedPreviewDelay
    }

    /// Restores every user-configurable value synchronously on the main thread.
    /// SwiftUI publishes after this call returns, so controls and runtime
    /// observers see the complete default set rather than a half-reset form.
    public func restoreDefaults() {
        isRestoringDefaults = true
        defer {
            isRestoringDefaults = false
            notifyWindowFiltersChanged()
        }
        for key in Self.configurableKeys {
            switch key {
            case .switcherEnabled: switcherEnabled = Defaults.switcherEnabled
            case .shortcut: shortcut = Defaults.shortcut
            case .persistentShortcut: persistentShortcut = Defaults.persistentShortcut
            case .currentAppShortcut: currentAppShortcut = Defaults.currentAppShortcut
            case .appTabsEnabled: appTabsEnabled = Defaults.appTabsEnabled
            case .appTabsShortcut: appTabsShortcut = Defaults.appTabsShortcut
            case .appearanceMode: appearanceMode = Defaults.appearanceMode
            case .expandedPreviewDelay:
                expandedPreviewDelay = Defaults.expandedPreviewDelay
            case .switcherRevealDelay: switcherRevealDelay = Defaults.switcherRevealDelay
            case .switcherDisplayPlacement:
                switcherDisplayPlacement = Defaults.switcherDisplayPlacement
            case .switcherDisplayID: switcherDisplayID = Defaults.switcherDisplayID
            case .includeOtherSpaces: includeOtherSpaces = Defaults.includeOtherSpaces
            case .includeOtherDisplays: includeOtherDisplays = Defaults.includeOtherDisplays
            case .includeMinimizedWindows:
                includeMinimizedWindows = Defaults.includeMinimizedWindows
            case .includeHiddenApplicationWindows:
                includeHiddenApplicationWindows = Defaults.includeHiddenApplicationWindows
            case .includePictureInPictureWindows:
                includePictureInPictureWindows = Defaults.includePictureInPictureWindows
            case .showTabCounts: showTabCounts = Defaults.showTabCounts
            case .panelPadding: panelPadding = Defaults.panelPadding
            case .thumbnailWidth: thumbnailWidth = Defaults.thumbnailWidth
            case .iconSize: iconSize = Defaults.iconSize
            case .titleTruncation: titleTruncation = Defaults.titleTruncation
            case .previewScaling: previewScaling = Defaults.previewScaling
            case .previewBadgePlacement: previewBadgePlacement = Defaults.previewBadgePlacement
            case .previewBadgeSize: previewBadgeSize = Defaults.previewBadgeSize
            case .showMenuBarItem: showMenuBarItem = Defaults.showMenuBarItem
            case .showDockIcon: showDockIcon = Defaults.showDockIcon
            case .automaticUpdateChecks:
                automaticUpdateChecks = Defaults.automaticUpdateChecks
            case .launchAtLogin:
                // mirrors a system registration; Restore Defaults leaves it
                break
            case .navigationPreviewDelay, .firstLaunchCompleted:
                preconditionFailure("Internal keys must never participate in Restore Defaults")
            }
        }
    }

    public var windowInclusionPolicy: WindowInclusionPolicy {
        WindowInclusionPolicy(
            includeMinimizedWindows: includeMinimizedWindows,
            includeHiddenApplicationWindows: includeHiddenApplicationWindows,
            includePictureInPictureWindows: includePictureInPictureWindows,
            includeOtherSpaces: includeOtherSpaces,
            includeOtherDisplays: includeOtherDisplays)
    }

    private func notifyWindowFiltersChanged() {
        guard !isRestoringDefaults else { return }
        NotificationCenter.default.post(name: Self.windowFiltersDidChange, object: self)
    }
}
