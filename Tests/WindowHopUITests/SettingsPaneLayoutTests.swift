import AppKit
import SwiftUI
import Testing
import WindowHopKit
import WindowHopTestSupport

@testable import WindowHopUI

extension SharedAppState {
    /// Every Settings pane has the one size of `SettingsPaneSize`, whatever it
    /// shows; a pane longer than that scrolls (#203).
    @MainActor
    final class SettingsPaneLayoutTests {
        private var isolated: IsolatedPreferences!

        init() throws {
            isolated = try IsolatedPreferences()
        }

        isolated deinit {
            isolated.remove()
            isolated = nil
        }

        private static let unbounded = CGSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude)

        /// The height of a pane's whole content, as if nothing scrolled.
        private func contentHeight(of pane: SettingsPane) -> CGFloat {
            _ = NSApplication.shared
            let content = pane.makeViewController(isolated.settingsDependencies).rootView
                .frame(width: DesignTokens.settingsPaneWidth)
                .fixedSize(horizontal: false, vertical: true)
            return NSHostingController(rootView: content).sizeThatFits(in: Self.unbounded).height
        }

        @Test func theSizeIsFixedAndShorterOnlyOnASmallDisplay() {
            let fixed = CGSize(width: DesignTokens.settingsPaneWidth, height: DesignTokens.settingsPaneHeight)
            #expect(SettingsPaneSize.fitting(usableHeight: 1_400) == fixed)
            #expect(SettingsPaneSize.fitting(usableHeight: nil) == fixed)
            let small = SettingsPaneSize.fitting(usableHeight: 640)
            #expect(small == CGSize(width: fixed.width, height: 640 - DesignTokens.settingsWindowChromeAllowance))
            #expect(
                SettingsPaneSize.fitting(usableHeight: 100).height == DesignTokens.settingsPaneMinimumHeight)
        }

        /// The reason for the height: these panes never scroll at the fixed size.
        @Test(arguments: [SettingsPane.general, .switcher, .about])
        func thePaneFitsWithoutScrolling(_ pane: SettingsPane) {
            #expect(contentHeight(of: pane) <= DesignTokens.settingsPaneHeight)
        }

        /// The preview-only rows appear in Window Previews and nowhere else.
        @Test func appearancePaneGrowsForWindowPreviews() {
            isolated.preferences.appearanceMode = .appIcons
            let icons = contentHeight(of: .appearance)
            isolated.preferences.appearanceMode = .windowPreviews
            #expect(contentHeight(of: .appearance) > icons)
        }

        /// List hides the Window Previews rows and has no size slider (#147),
        /// so its content is shorter than App Icons'.
        @Test func appearancePaneInListHasNoPreviewRows() {
            isolated.preferences.appearanceMode = .appIcons
            let icons = contentHeight(of: .appearance)
            isolated.preferences.appearanceMode = .list
            #expect(contentHeight(of: .appearance) < icons)
        }

        /// The Preview section is a picture: one image for VoiceOver (#203).
        @Test(.enabled("needs Accessibility trust to ask the app") { AXIsProcessTrusted() })
        func theMiniatureIsOneImage() {
            let elements = AppearanceModePickerAccessibilityTests.elements(
                of: PanelSpacingPreview(
                    mode: .windowPreviews, showTabCounts: false, padding: 16, canvasWidth: 188, iconSize: 88))
            let labelled = elements.filter { $0.label?.isEmpty == false }
            #expect(labelled.count == 1)
            #expect(labelled.first?.role == NSAccessibility.Role.image.rawValue)
            #expect(!elements.contains { $0.role == NSAccessibility.Role.button.rawValue })
        }

        /// The style moved to Appearance (#142): Switcher no longer changes
        /// with it.
        @Test func switcherPaneNoLongerDependsOnTheStyle() {
            isolated.preferences.appearanceMode = .appIcons
            let icons = contentHeight(of: .switcher)
            isolated.preferences.appearanceMode = .windowPreviews
            #expect(contentHeight(of: .switcher) == icons)
        }

        @Test func panesAreInPresentationOrder() {
            #expect(
                SettingsPane.allCases.map(\.rawValue)
                    == ["general", "shortcuts", "switcher", "appearance", "diagnostics", "about"])
            #expect(SettingsPane.appearance.title == "Appearance")
            #expect(SettingsPane.diagnostics.title == "Diagnostics")
        }

        @Test func paneIdentifiersAreUnique() {
            // the selected pane is restored by identifier, so duplicates would make
            // reopening Settings land on the wrong pane
            let identifiers = SettingsPane.allCases.map(\.rawValue)
            #expect(Set(identifiers).count == identifiers.count)
        }

        /// 2.0.0 saved one of six identifiers; each reopens the pane that holds
        /// its controls now, and `appearance` names the Appearance pane again (#142).
        @Test func savedIdentifiersFromTwoPointZeroMapToTheirNewPanes() {
            let expected: [String: SettingsPane] = [
                "general": .general, "shortcuts": .shortcuts, "windows": .switcher,
                "appearance": .appearance, "updates": .about, "about": .about, "switcher": .switcher,
            ]
            for (saved, pane) in expected {
                #expect(SettingsPane(savedIdentifier: saved) == pane, "\(saved)")
            }
            #expect(SettingsPane(savedIdentifier: "unknown") == nil)
        }
    }
}
