import Foundation
import Observation

/// The General pane's launch-at-login state: the login-item status macOS
/// reports plus whether the last requested change failed.
///
/// `refresh()` only reads — it runs when the pane appears and when WindowHop
/// becomes active, so a change made in System Settings shows up without any
/// polling, and opening Settings can never register a login item. `request(_:)`
/// is the only path that changes the registration, and it records the
/// person's intent in `Preferences.launchAtLogin` only when the change did not
/// fail.
@MainActor
@Observable
public final class LaunchAtLoginModel {
    public private(set) var status: LoginItemStatus
    public private(set) var failed = false

    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let readStatus: () -> LoginItemStatus
    @ObservationIgnored private let change: (Bool) -> LoginItemChange
    @ObservationIgnored private let openLoginItemsSettingsAction: () -> Void

    /// The closures are the app's `LoginItem`; a test passes its own.
    public init(
        preferences: Preferences,
        readStatus: @escaping () -> LoginItemStatus,
        change: @escaping (Bool) -> LoginItemChange,
        openLoginItemsSettings: @escaping () -> Void
    ) {
        self.preferences = preferences
        self.readStatus = readStatus
        self.change = change
        self.openLoginItemsSettingsAction = openLoginItemsSettings
        status = readStatus()
    }

    /// A status that changed since the failed request supersedes its message.
    public func refresh() {
        let current = readStatus()
        guard current != status else { return }
        status = current
        failed = false
    }

    public func request(_ on: Bool) {
        let result = change(on)
        status = result.status
        failed = result.failed
        if !result.failed {
            preferences.launchAtLogin = on
        }
    }

    public func openLoginItemsSettings() {
        openLoginItemsSettingsAction()
    }
}
