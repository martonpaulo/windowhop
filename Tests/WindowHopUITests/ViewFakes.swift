import AppKit
import WindowHopKit
import WindowHopTestSupport

@testable import WindowHopUI

/// A preview cache a test fills by hand, for the panel's port.
@MainActor
final class FakePreviewCache: PreviewCache {
    private var stored: [AnyHashable: (image: NSImage, spec: TileCaptureSpec)] = [:]

    func cachedPreview(for id: AnyHashable, spec: TileCaptureSpec) -> NSImage? {
        stored[id].flatMap { $0.spec == spec ? $0.image : nil }
    }

    func storeForTesting(_ image: NSImage, for id: AnyHashable, spec: TileCaptureSpec) {
        stored[id] = (image, spec)
    }
}

/// An updater that never runs, as in any development build.
@MainActor
final class InertUpdater: Updater {
    let isAvailable = false
    let availableVersion: String? = nil
    let lastCheckDate: Date? = nil
    var automaticallyChecksForUpdates = true
    func checkForUpdates() {}
}

@MainActor
final class IsolatedPreviews: IsolatedPreferences {
    let previews = FakePreviewCache()
}

extension IsolatedPreferences {
    /// Settings content over these preferences.
    var settingsDependencies: SettingsDependencies {
        SettingsDependencies(
            preferences: preferences,
            restorer: SettingsDefaultsRestorer(preferences: preferences, applyAutomaticUpdateChecks: { _ in }),
            updateManager: InertUpdater(), system: .fixed(), setShortcutRecordingActive: { _ in },
            evictPreviews: {}, diagnostics: .fixed([]))
    }
}
