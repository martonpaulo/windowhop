import SwiftUI
import WindowHopKit

/// Settings › Shortcuts › "Tabs of the current app" (#192): the switch of the
/// opt-in tabs list and, while it is on, its recorder. Like Open WindowHop, the
/// list loses its shortcut, with an explanation, when a switcher shortcut takes
/// the same chord.
struct AppTabsSection: View {
    @Bindable var preferences: Preferences
    let hint: SwitchingGuide.Phrase
    /// Pauses the event tap while the recorder records.
    let onRecording: (Bool) -> Void
    let systemShortcuts: @MainActor () -> [PersistentShortcut]
    @State private var validationMessage: String?

    var body: some View {
        Section {
            Toggle(isOn: $preferences.appTabsEnabled) {
                Text("List the tabs of the current app")
                Text("Every tab of every window of the app in front, in a separate list.")
            }
            if preferences.appTabsEnabled {
                LabeledContent {
                    ShortcutRecorderField(
                        shortcut: $preferences.appTabsShortcut,
                        validationMessage: $validationMessage,
                        switcherShortcut: preferences.shortcut,
                        currentAppShortcut: preferences.currentAppShortcut,
                        otherShortcut: .openWindowHop(preferences.persistentShortcut),
                        accessibilityName: String(localized: "List tabs shortcut"),
                        onRecordingChanged: onRecording, systemShortcuts: systemShortcuts
                    )
                    .frame(width: DesignTokens.settingsRecorderWidth)
                } label: {
                    Text("List tabs")
                    Text(hint.display)
                        .accessibilityLabel(hint.spoken)
                }
            }
            if let validationMessage {
                Text(validationMessage)
                    .settingsNote()
            }
        } header: {
            Text("Tabs of the current app")
        } footer: {
            Text(
                "Works in Safari, Chromium browsers, Finder and other apps with macOS tabs. A window with no tabs is listed as a window."
            )
            .settingsNote()
        }
        .onChange(of: preferences.shortcut) { clearConflictingShortcut() }
        .onChange(of: preferences.currentAppShortcut) { clearConflictingShortcut() }
        .onDisappear { validationMessage = nil }
    }

    private func clearConflictingShortcut() {
        guard
            let error = preferences.appTabsShortcut?.validate(
                against: preferences.shortcut, currentApp: preferences.currentAppShortcut)
        else { return }
        preferences.appTabsShortcut = nil
        validationMessage = error.explanation
    }
}
