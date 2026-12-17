import WindowHopAccessibility
import WindowHopCapture
import WindowHopKeyboard
import WindowHopKit
import WindowHopLoginItem
import WindowHopUI
import WindowHopUpdates

extension SystemAccess {
    /// The running Mac, through the system adapters.
    public static var live: SystemAccess {
        SystemAccess(
            accessibility: Accessibility(
                isGranted: { AccessibilityPermission.isGranted },
                isTranslocated: { AccessibilityPermission.isTranslocated },
                prompt: AccessibilityPermission.prompt,
                openSettings: AccessibilityPermission.openSystemSettings,
                resetStaleGrant: AccessibilityPermission.resetStaleGrant),
            screenRecording: ScreenRecording(
                status: { ScreenRecordingPermission.status },
                request: { ScreenRecordingPermission.request() },
                openSettings: ScreenRecordingPermission.openSystemSettings),
            loginItem: LoginItem(
                status: { WindowHopLoginItem.LoginItem.status },
                change: { WindowHopLoginItem.LoginItem.set($0) },
                openSettings: WindowHopLoginItem.LoginItem.openLoginItemsSettings),
            systemShortcuts: SystemShortcuts.enabled)
    }
}

// The adapters fill the ports the views own.
extension PreviewProvider: PreviewCache {}
extension UpdateManager: Updater {}

extension DiagnosticsSource {
    /// The live engine: the store's diagnostics, its rescan and its second
    /// change consumer.
    public init(store: WindowStore) {
        self.init(
            load: { await store.diagnostics() },
            rescan: { store.rescan() },
            observe: { store.onDiagnosticsChange = $0 })
    }
}
