import Foundation
import ServiceManagement
import WindowHopKit

/// Launch-at-login via SMAppService (macOS 13+).
///
/// `SMAppService.mainApp` is documented as the *main application's* login
/// service, so it only means anything when the running binary really is an
/// application bundle. Registering a bare executable — a `swift build` product
/// run from a terminal — schedules that executable at login, which pops a
/// terminal window on the next login. WindowHop therefore refuses to enable
/// outside a bundle; disabling stays available, so a registration made before
/// this guard can still be removed. Failures are reported, never fatal.
///
/// Every result is read back from `SMAppService.Status`, never assumed from
/// the request: https://developer.apple.com/documentation/servicemanagement/smappservice/status-swift.enum
public enum LoginItem {
    private static var service: LoginItemService {
        LoginItemService(
            status: {
                switch SMAppService.mainApp.status {
                case .enabled: .enabled
                case .requiresApproval: .requiresApproval
                case .notRegistered: .notRegistered
                case .notFound: .notFound
                @unknown default: .notFound
                }
            },
            register: { try SMAppService.mainApp.register() },
            unregister: { try SMAppService.mainApp.unregister() })
    }

    /// Reads the registration; never registers or unregisters anything.
    public static var status: LoginItemStatus { LoginItemRules.status(bundle: .main, service: service) }

    /// Only a user-initiated change, or the first-launch intent, calls this.
    @discardableResult
    public static func set(_ enabled: Bool) -> LoginItemChange {
        LoginItemRules.set(enabled, bundle: .main, service: service)
    }

    /// The native recovery destination for `requiresApproval`.
    public static func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
