import Foundation

/// What ServiceManagement holds for the app, as `SMAppService.Status` names it.
public enum LoginItemRegistration: Sendable {
    case enabled
    case requiresApproval
    case notRegistered
    case notFound
}

/// The ServiceManagement boundary. The app's `LoginItem` fills it with
/// `SMAppService`; a test substitutes it, so no automated run can ever touch
/// the machine's real login items.
public struct LoginItemService {
    public var status: () -> LoginItemRegistration
    public var register: () throws -> Void
    public var unregister: () throws -> Void

    public init(
        status: @escaping () -> LoginItemRegistration,
        register: @escaping () throws -> Void,
        unregister: @escaping () throws -> Void
    ) {
        self.status = status
        self.register = register
        self.unregister = unregister
    }
}

/// How a registration reads in Settings, and how a requested change is made and
/// judged (`LoginItem` documents why a bare executable is refused).
public enum LoginItemRules {
    public static func status(bundle: Bundle, service: LoginItemService) -> LoginItemStatus {
        status(service.status(), bundled: AppBundle.isApplication(bundle))
    }

    /// `notFound` does not prove a bundled app cannot register: on macOS 26 an
    /// application bundle that has never registered reads `notFound`, not
    /// `notRegistered`. Mapping it to unavailable would lock the toggle for
    /// good, so a bundled app shows Off and lets `register()` decide; a failed
    /// attempt is then reported as a failure. Outside a bundle nothing can be
    /// registered, so an unregistered bare executable is unavailable.
    public static func status(_ status: LoginItemRegistration, bundled: Bool) -> LoginItemStatus {
        switch status {
        case .enabled: return .enabled
        case .requiresApproval: return .requiresApproval
        case .notRegistered, .notFound: return bundled ? .disabled : .unavailable
        }
    }

    /// Performs the change, then reads the status back: the result is what
    /// macOS holds, never the requested value. A thrown error matters only when
    /// the status read afterwards does not match the request — a registration
    /// that waits for approval is not a failure.
    @discardableResult
    public static func set(_ enabled: Bool, bundle: Bundle, service: LoginItemService) -> LoginItemChange {
        let current = status(bundle: bundle, service: service)
        // checked before the no-op shortcut: an unbundled build must report
        // failure rather than silently agreeing that it is already enabled
        if enabled && !AppBundle.isApplication(bundle) {
            return LoginItemChange(status: current, failed: true)
        }
        guard current.isOn != enabled else {
            return LoginItemChange(status: current, failed: false)
        }
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            // the status read below decides whether the request took effect
        }
        let after = status(bundle: bundle, service: service)
        return LoginItemChange(status: after, failed: after.isOn != enabled)
    }
}
