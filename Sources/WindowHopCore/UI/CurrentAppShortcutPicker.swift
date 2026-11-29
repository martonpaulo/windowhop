import SwiftUI
import WindowHopKit

/// Settings › Shortcuts › "Switch windows of the current app" (#138): Off or
/// one of the `CurrentAppShortcut` chords. Choosing a chord the Open WindowHop
/// shortcut already uses clears that shortcut and says which one it was: the
/// last explicit choice wins, explained, as for the switcher shortcut.
struct CurrentAppShortcutPicker: View {
    @Bindable var preferences: Preferences
    let hint: SwitchingGuide.Phrase
    @Binding var validationMessage: String?

    var body: some View {
        Picker(selection: $preferences.currentAppShortcut) {
            Text("Off").tag(CurrentAppShortcut?.none)
            Divider()
            ForEach(CurrentAppShortcut.allCases) { option in
                Text(option.displayName)
                    .accessibilityLabel(option.spokenName)
                    .tag(CurrentAppShortcut?.some(option))
            }
        } label: {
            Text("Switch windows of the current app")
            Text(hint.display)
                .accessibilityLabel(hint.spoken)
        }
        .pickerStyle(.menu)
        .onChange(of: preferences.currentAppShortcut) { _, newValue in
            if let current = preferences.persistentShortcut,
                current.validate(against: preferences.shortcut, currentApp: newValue) != nil
            {
                preferences.persistentShortcut = nil
                validationMessage = current.clearedForCurrentAppExplanation
            } else {
                // a note about an earlier change no longer describes this one
                validationMessage = nil
            }
        }
    }
}
