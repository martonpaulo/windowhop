import AppKit
import SwiftUI
import WindowHopKit

/// How the switcher looks: its style, what a tile shows, and the panel's
/// spacing (#142). Only bounded options, each covered by Restore Defaults.
struct AppearancePane: View {
    @Bindable var preferences: Preferences
    let evictPreviews: () -> Void
    private let screenRecording: SystemAccess.ScreenRecording
    @State private var screenRecordingStatus: ScreenRecordingStatus

    init(
        preferences: Preferences, screenRecording: SystemAccess.ScreenRecording, evictPreviews: @escaping () -> Void
    ) {
        self.preferences = preferences
        self.screenRecording = screenRecording
        self.evictPreviews = evictPreviews
        _screenRecordingStatus = State(initialValue: screenRecording.status())
    }

    private var previewsSelected: Bool { preferences.appearanceMode == .windowPreviews }

    var body: some View {
        Form {
            Section {
                AppearanceModePicker(selection: $preferences.appearanceMode)
                    .onChange(of: preferences.appearanceMode) { _, newValue in
                        // ask for the permission only when the user opts into previews
                        if newValue.capturesWindowPreviews, !screenRecording.status().isAuthorized {
                            screenRecording.request()
                            screenRecordingStatus = screenRecording.status()
                        }
                        if !newValue.capturesWindowPreviews {
                            // a style without snapshots has no reason to retain any
                            evictPreviews()
                        }
                    }
                Toggle(isOn: $preferences.showTabCounts) {
                    Text("Show tab counts")
                    Text("The number of tabs in a window, beside its title.")
                }
                OptionPicker(
                    selection: $preferences.titleTruncation, title: Text("Shorten long titles"),
                    detail: Text("Where the “…” goes in a window title that is too long to show in full.")
                )
                .pickerStyle(.segmented)
                // App Icons has no snapshot to enlarge and needs no extra
                // permission; the stored delay is kept for a switch back
                if previewsSelected {
                    OptionPicker(
                        selection: $preferences.expandedPreviewDelay, title: Text("Enlarge preview after a pause"),
                        detail: Text("The window is not activated until you confirm.")
                    )
                    .pickerStyle(.menu)
                    LabeledContent {
                        PermissionStatus(granted: screenRecordingStatus.isAuthorized)
                    } label: {
                        Text("Screen Recording")
                        Text("Captured only while the switcher is open. Never saved to disk or sent.")
                    }
                    if !screenRecordingStatus.isAuthorized {
                        Button(
                            screenRecordingStatus == .notDetermined
                                ? "Grant Permission…"
                                : "Open System Settings…"
                        ) {
                            if screenRecordingStatus == .notDetermined {
                                screenRecording.request()
                                screenRecordingStatus = screenRecording.status()
                            } else {
                                screenRecording.openSettings()
                            }
                        }
                    }
                }
            } header: {
                Text("Style")
            }
            // above the sliders, so a longer pane scrolls with the picture and the
            // slider that changes it both in view (#203)
            Section {
                PanelSpacingPreview(
                    mode: preferences.appearanceMode,
                    showTabCounts: preferences.showTabCounts,
                    padding: preferences.panelPadding,
                    canvasWidth: preferences.thumbnailWidth,
                    iconSize: preferences.iconSize,
                    badgeStyle: preferences.previewBadgeStyle)
            } header: {
                Text("Preview")
            }
            Section {
                PointSlider(
                    value: $preferences.panelPadding,
                    setting: .panelPadding,
                    defaultValue: Preferences.Defaults.panelPadding,
                    title: Text("Panel padding"),
                    detail: Text("The space inside the panel's edge, equal on all four sides."))
                if let size = StyleSizeControl(mode: preferences.appearanceMode) {
                    PointSlider(
                        value: size.binding(preferences), setting: size.setting,
                        defaultValue: size.defaultValue, title: Text(size.title), detail: Text(size.detail))
                }
                // the scaling of the canvas Thumbnail size sets, so it sits under it
                if previewsSelected {
                    OptionPicker(
                        selection: $preferences.previewScaling, title: Text("Preview scaling"),
                        detail: Text(
                            "Fill covers each preview and crops the window's edges. Fit shows the whole window, with space around it."
                        )
                    )
                    .pickerStyle(.segmented)
                    // the badge sits on that canvas, so its controls follow (#141)
                    PreviewBadgeControls(preferences: preferences)
                }
            } header: {
                Text("Size and spacing")
            }
        }
        .settingsPane()
        .onReceive(
            NotificationCenter.default.publisher(
                for: NSApplication.didBecomeActiveNotification)
        ) { _ in
            screenRecordingStatus = screenRecording.status()
        }
    }
}

/// App Icons, Window Previews or List, chosen by a thumbnail of each, like the
/// appearance picker in System Settings. It is one control for VoiceOver, with
/// each option a selectable button.
struct AppearanceModePicker: View {
    @Binding var selection: AppearanceMode

    var body: some View {
        HStack(spacing: DesignTokens.settingsStyleOptionSpacing) {
            ForEach(AppearanceMode.allCases) { mode in
                let selected = selection == mode
                Button {
                    selection = mode
                } label: {
                    VStack(spacing: DesignTokens.settingsStyleLabelSpacing) {
                        StyleThumbnail(mode: mode)
                            .overlay(
                                RoundedRectangle(
                                    cornerRadius: DesignTokens.settingsStyleThumbnailCornerRadius
                                        + DesignTokens.settingsStyleSelectionInset
                                )
                                .inset(by: -DesignTokens.settingsStyleSelectionInset)
                                .strokeBorder(
                                    selected ? Color.accentColor : .clear,
                                    lineWidth: DesignTokens.settingsStyleSelectionWidth))
                        Text(mode.displayName)
                            .foregroundStyle(selected ? .primary : .secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DesignTokens.settingsStylePickerPadding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Switcher style")
    }
}
