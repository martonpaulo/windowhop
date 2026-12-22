import AppKit
import Testing
import WindowHopKit
import WindowHopSupport
import WindowHopTestSupport

@testable import WindowHopUI

extension SharedAppState {
    /// The tile advertises the AXButton role, so assistive technology expects the
    /// standard Press action to activate the window exactly like a pointer click,
    /// without ever reaching the separate Close custom action.
    @MainActor
    struct SwitcherTileAccessibilityTests {
        private func makeItem(id: String, title: String) -> SwitcherItem {
            SwitcherItem(
                id: AnyHashable(id), window: nil, title: title,
                appName: "Test App", icon: nil, tabCount: nil)
        }

        private func configuredTile(
            item: SwitcherItem,
            mode: AppearanceMode = .appIcons
        ) -> SwitcherTileView {
            let tile = SwitcherTileView()
            tile.configure(item: item, mode: mode, showTabCounts: false, canvasWidth: 188, preview: nil)
            return tile
        }

        @Test func pressWithoutCallbackReportsNoAction() {
            let tile = configuredTile(item: makeItem(id: "a", title: "A"))

            #expect(!tile.accessibilityPerformPress())
        }

        @Test func pressDispatchesActivationExactlyOnce() {
            let tile = configuredTile(item: makeItem(id: "a", title: "A"))
            var activations = 0
            tile.onClick = { activations += 1 }

            #expect(tile.accessibilityPerformPress())
            #expect(activations == 1)
        }

        @Test func pressNeverInvokesCloseRequest() {
            let tile = configuredTile(item: makeItem(id: "a", title: "A"))
            var closeRequests = 0
            tile.onClick = {}
            tile.onCloseRequest = { closeRequests += 1 }

            #expect(tile.accessibilityPerformPress())
            #expect(closeRequests == 0)
        }

        /// Tiles are pooled, so a reused tile must activate its current target
        /// rather than the window it displayed before reconfiguration.
        @Test func pooledTileActivatesItsCurrentTarget() {
            let tile = configuredTile(item: makeItem(id: "a", title: "A"))
            var staleActivations = 0
            tile.onClick = { staleActivations += 1 }

            tile.configure(
                item: makeItem(id: "b", title: "B"),
                mode: .windowPreviews, showTabCounts: true, canvasWidth: 188, preview: nil)
            var currentActivations = 0
            tile.onClick = { currentActivations += 1 }

            #expect(tile.accessibilityPerformPress())
            #expect(currentActivations == 1)
            #expect(staleActivations == 0)
        }

        /// Two same-app windows sharing a raw title are told apart by the collision
        /// qualifier in both the visible title and the spoken label (issue #92).
        @Test func collidingTitlesGetDistinctLabels() {
            let work = SwitcherItem(
                id: AnyHashable("w"), window: nil, title: "Notes.txt",
                displayTitle: "Notes.txt — Work",
                appName: "TextEdit", icon: nil, tabCount: nil)
            let home = SwitcherItem(
                id: AnyHashable("h"), window: nil, title: "Notes.txt",
                displayTitle: "Notes.txt — Home",
                appName: "TextEdit", icon: nil, tabCount: nil)

            let workLabel = configuredTile(item: work).accessibilityLabel()
            let homeLabel = configuredTile(item: home).accessibilityLabel()

            #expect(workLabel == "Notes.txt — Work, TextEdit")
            #expect(workLabel != homeLabel)
            #expect(work.title == "Notes.txt", "the raw title stays for matching")
        }

        /// The expanded preview and the close confirmation name a colliding window
        /// the same way its tile does (issue #112).
        @Test func collidingTitlesStayDistinctInPreviewAndCloseConfirmation() {
            let work = SwitcherItem(
                id: AnyHashable("w"), window: nil, title: "Notes.txt",
                displayTitle: "Notes.txt — Work",
                appName: "TextEdit", icon: nil, tabCount: nil)
            let home = SwitcherItem(
                id: AnyHashable("h"), window: nil, title: "Notes.txt",
                displayTitle: "Notes.txt — Home",
                appName: "TextEdit", icon: nil, tabCount: nil)

            #expect(
                SwitcherTileView.closeConfirmationMessage(for: work) == "Close “Notes.txt — Work” in TextEdit?")
            #expect(
                SwitcherTileView.closeConfirmationMessage(for: work)
                    != SwitcherTileView.closeConfirmationMessage(for: home))

            let preview = ExpandedPreviewView()
            preview.updateMetadata(item: work)
            #expect(
                (preview.accessibilityValue() as? String) == "Expanded preview of Notes.txt — Work, TextEdit")
        }

        /// The hover Close control is a button that names the window it closes, in
        /// every style, and a pooled tile renames it for its current window (#147).
        /// Unbordered and drawn by hand, it read as AXUnknown before it set its role.
        @Test func closeControlIsAButtonNamingItsWindow() {
            for mode in AppearanceMode.allCases {
                let tile = configuredTile(item: makeItem(id: "a", title: "Notes.txt — Work"), mode: mode)
                let close = tile.closeControlForTesting

                #expect(close.isAccessibilityElement(), "\(mode)")
                #expect(close.accessibilityRole() == .button, "\(mode)")
                #expect(close.accessibilityLabel() == "Close Notes.txt — Work", "\(mode)")

                tile.configure(
                    item: makeItem(id: "b", title: "Inbox"), mode: mode, showTabCounts: false,
                    canvasWidth: 188, preview: nil)
                #expect(close.accessibilityLabel() == "Close Inbox", "\(mode)")
            }
        }

        @Test func displayTitleDefaultsToTheRawTitle() {
            let item = makeItem(id: "a", title: "Untitled")
            #expect(item.displayTitle == "Untitled")
            #expect(configuredTile(item: item).accessibilityLabel() == "Untitled, Test App")
        }

        /// A pooled tile parked out of the visible list has no callback, so it must
        /// not report a successful action in either appearance.
        @Test func detachedTileRejectsPressInBothAppearances() {
            for mode in AppearanceMode.allCases {
                let tile = configuredTile(item: makeItem(id: "a", title: "A"), mode: mode)
                tile.onClick = {}
                tile.onClick = nil

                #expect(!tile.accessibilityPerformPress(), "mode: \(mode)")
            }
        }

        /// The tab count reaches the label through the String Catalog; an integer
        /// interpolated into `String(localized:)` would gain the locale's grouping
        /// ("1,200 tabs"), so the count keeps the digits it had before the catalog (#99).
        @Test func tabCountKeepsItsDigitsUnformatted() {
            let item = SwitcherItem(
                id: AnyHashable("a"), window: nil, title: "Docs",
                appName: "Browser", icon: nil, tabCount: 1200)

            #expect(
                SwitcherTileView.accessibilityText(for: item, showTabCounts: true) == "Docs, Browser, 1200 tabs")
        }

        // MARK: - Window letters (#139)

        private func lettered(_ id: String, _ label: String?) -> SwitcherItem {
            var item = makeItem(id: id, title: "A window with a fairly long title that wraps")
            item.shortcut = label.map { WindowShortcut(keyCode: 38, label: $0) }
            return item
        }

        @Test func aLetteredTileNamesItsLetterInTheHintNotTheLabel() {
            let tile = configuredTile(item: lettered("a", "⌥J"))
            #expect(tile.accessibilityHelp() == "Press ⌥J to switch to this window")
            #expect(
                tile.accessibilityLabel()
                    == SwitcherTileView.accessibilityText(for: lettered("a", "⌥J"), showTabCounts: false))
            #expect(configuredTile(item: lettered("b", nil)).accessibilityHelp() == nil)
        }

        @Test func aReassignedPooledTileUpdatesOrClearsItsHint() {
            let tile = configuredTile(item: lettered("a", "⌥J"))
            tile.configure(
                item: lettered("b", "⌥K"), mode: .appIcons, showTabCounts: false, canvasWidth: 188, preview: nil)
            #expect(tile.accessibilityHelp() == "Press ⌥K to switch to this window")
            tile.configure(
                item: lettered("c", nil), mode: .appIcons, showTabCounts: false, canvasWidth: 188, preview: nil)
            #expect(tile.accessibilityHelp() == nil)
            tile.layoutSubtreeIfNeeded()
            #expect(tile.keycapFrameForTesting == nil)
        }

        /// The keycap sits on the canvas, never in the title zone: the title's
        /// frame is the same with and without a letter, in both appearances.
        @Test func theKeycapNeverMovesTheTitleOrOverlapsTheOverlays() {
            for mode in AppearanceMode.allCases {
                let plain = configuredTile(item: lettered("a", nil), mode: mode)
                let keyed = configuredTile(item: lettered("a", "⌥W"), mode: mode)
                for tile in [plain, keyed] {
                    tile.frame = NSRect(
                        origin: .zero,
                        size: SwitcherTileView.Metrics.metrics(for: mode, showTabCounts: false, canvasWidth: 188)
                            .tileSize)
                    tile.layoutSubtreeIfNeeded()
                }
                let keycap = keyed.keycapFrameForTesting
                #expect(keycap != nil, "\(mode)")
                #expect(plain.titleFrameForTesting == keyed.titleFrameForTesting, "\(mode)")
                if let keycap {
                    #expect(keyed.bounds.contains(keycap), "\(mode)")
                    #expect(!keycap.intersects(keyed.titleFrameForTesting), "\(mode)")
                    #expect(!keycap.intersects(keyed.closeFrameForTesting), "\(mode)")
                    if mode == .windowPreviews {
                        #expect(!keycap.intersects(keyed.badgeFrameForTesting), "\(mode)")
                    }
                }
            }
        }

        /// Nothing moves VoiceOver into the panel, so the selection announcement
        /// is what tells a VoiceOver user the letter.
        @Test func theSelectionAnnouncementSpeaksTheLetter() throws {
            let isolated = try IsolatedPreferences()
            defer { isolated.remove() }
            var spoken: [String] = []
            let announcer = SelectionAnnouncer(preferences: isolated.preferences) { _, text in spoken.append(text) }
            let keyed = lettered("a", "⌥J")
            announcer.announce(keyed)
            announcer.announce(lettered("b", nil))
            #expect(
                spoken == [
                    SwitcherTileView.accessibilityText(for: keyed, showTabCounts: false)
                        + ". Press ⌥J to switch to this window",
                    SwitcherTileView.accessibilityText(for: lettered("b", nil), showTabCounts: false),
                ])
        }

        @Test func aLetterChangeIsContentAnUnchangedLetterIsNot() {
            let j = SwitcherTileView.Content(
                item: lettered("a", "⌥J"), mode: .appIcons, showTabCounts: false, canvasWidth: 188)
            let k = SwitcherTileView.Content(
                item: lettered("a", "⌥K"), mode: .appIcons, showTabCounts: false, canvasWidth: 188)
            #expect(j != k)
            #expect(
                j
                    == SwitcherTileView.Content(
                        item: lettered("a", "⌥J"), mode: .appIcons, showTabCounts: false, canvasWidth: 188))
        }
    }
}
