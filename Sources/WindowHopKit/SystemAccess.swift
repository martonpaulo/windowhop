import Foundation

/// Whether macOS lets WindowHop record the screen, which only the optional
/// Window Previews appearance needs.
public enum ScreenRecordingStatus: Equatable, Sendable {
    case authorized
    case notDetermined
    case denied
    /// Kept distinct in the UI/state contract even though current public
    /// macOS capture APIs report restricted access as a failed preflight.
    case restricted

    public var isAuthorized: Bool { self == .authorized }
    public var requiresPermission: Bool { !isAuthorized }

    /// Public macOS preflight currently collapses restricted into a failed
    /// grant; callers with a stronger public signal can preserve it here.
    public static func classify(
        preflightGranted: Bool, hasRequested: Bool, isRestricted: Bool
    ) -> ScreenRecordingStatus {
        if preflightGranted { return .authorized }
        if isRestricted { return .restricted }
        return hasRequested ? .denied : .notDetermined
    }
}

/// What Settings and the onboarding window read from macOS and ask of it: the
/// port between the views and the system adapters (#191). The app fills it with
/// `SystemAccess.live`; a test passes fixed answers, so a view never touches the
/// machine's permissions or login items.
@MainActor
public struct SystemAccess {
    public struct Accessibility {
        public var isGranted: () -> Bool
        public var isTranslocated: () -> Bool
        public var prompt: () -> Void
        public var openSettings: () -> Void
        public var resetStaleGrant: () -> Void

        public init(
            isGranted: @escaping () -> Bool, isTranslocated: @escaping () -> Bool = { false },
            prompt: @escaping () -> Void = {}, openSettings: @escaping () -> Void = {},
            resetStaleGrant: @escaping () -> Void = {}
        ) {
            self.isGranted = isGranted
            self.isTranslocated = isTranslocated
            self.prompt = prompt
            self.openSettings = openSettings
            self.resetStaleGrant = resetStaleGrant
        }
    }

    public struct ScreenRecording {
        public var status: () -> ScreenRecordingStatus
        public var request: () -> Void
        public var openSettings: () -> Void

        public init(
            status: @escaping () -> ScreenRecordingStatus, request: @escaping () -> Void = {},
            openSettings: @escaping () -> Void = {}
        ) {
            self.status = status
            self.request = request
            self.openSettings = openSettings
        }
    }

    public struct LoginItem {
        public var status: () -> LoginItemStatus
        public var change: (Bool) -> LoginItemChange
        public var openSettings: () -> Void

        public init(
            status: @escaping () -> LoginItemStatus, change: @escaping (Bool) -> LoginItemChange,
            openSettings: @escaping () -> Void = {}
        ) {
            self.status = status
            self.change = change
            self.openSettings = openSettings
        }
    }

    public var accessibility: Accessibility
    public var screenRecording: ScreenRecording
    public var loginItem: LoginItem
    /// The enabled macOS keyboard shortcuts, read when a chord is captured.
    public var systemShortcuts: @MainActor () -> [PersistentShortcut]

    public init(
        accessibility: Accessibility, screenRecording: ScreenRecording, loginItem: LoginItem,
        systemShortcuts: @escaping @MainActor () -> [PersistentShortcut]
    ) {
        self.accessibility = accessibility
        self.screenRecording = screenRecording
        self.loginItem = loginItem
        self.systemShortcuts = systemShortcuts
    }

    /// Fixed answers that change nothing, for a render or a test.
    public static func fixed(
        accessibilityGranted: Bool = true, screenRecording: ScreenRecordingStatus = .authorized,
        loginItem: LoginItemStatus = .unavailable
    ) -> SystemAccess {
        SystemAccess(
            accessibility: Accessibility(isGranted: { accessibilityGranted }),
            screenRecording: ScreenRecording(status: { screenRecording }),
            loginItem: LoginItem(
                status: { loginItem }, change: { _ in LoginItemChange(status: loginItem, failed: false) }),
            systemShortcuts: { [] })
    }
}
