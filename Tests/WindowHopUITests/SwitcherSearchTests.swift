import AppKit
import Testing
import WindowHopKit
import WindowHopSupport
import WindowHopTestSupport

@testable import WindowHopUI

extension SharedAppState {
    /// The typed text above the tiles (#208), in each of the three styles.
    @Suite(.needsDisplay)
    @MainActor
    final class SwitcherSearchTests {
        private var isolated: IsolatedPreviews!

        init() throws { isolated = try IsolatedPreviews() }

        isolated deinit {
            isolated.remove()
            isolated = nil
        }

        private func items(_ count: Int) -> [SwitcherItem] {
            (0..<count).map {
                SwitcherItem(
                    id: "w\($0)", window: nil, title: "Window \($0)", appName: "TestApp", icon: nil, tabCount: nil)
            }
        }

        private func panel(_ mode: AppearanceMode) -> SwitcherPanel {
            isolated.preferences.appearanceMode = mode
            return SwitcherPanel(
                preferences: isolated.preferences, previews: isolated.previews, rasterizableBackground: true)
        }

        private func search(_ text: String, of count: Int) -> ShownSearch {
            ShownSearch(text: text, listedCount: count)
        }

        @Test(arguments: AppearanceMode.allCases)
        func theFieldShowsTheTextAndTheCountInsideThePanel(mode: AppearanceMode) throws {
            let panel = panel(mode)
            let list = items(6)
            panel.update(items: list, selectedIndex: 0)
            #expect(panel.searchForTesting == nil, "nothing typed, no field")
            panel.update(items: Array(list.prefix(2)), selectedIndex: 0, search: search("win", of: 6))
            let shown = try #require(panel.searchForTesting)
            #expect(shown == ("win", "2 of 6"))
            let field = panel.searchFrameForTesting
            #expect(panel.panelBackgroundFrameForTesting.contains(field))
            #expect(!panel.showsNoMatchForTesting)
            for index in 0..<2 {
                let tile = try #require(panel.tileFrameForTesting(at: index))
                #expect(tile.maxY + panel.gridFrameForTesting.minY <= field.minY, "the field is above every tile")
            }
        }

        /// Typing changes the tiles, never the panel, so nothing jumps under the eyes.
        @Test(arguments: AppearanceMode.allCases)
        func thePanelKeepsItsSizeWhileThePersonTypes(mode: AppearanceMode) {
            let panel = panel(mode)
            let list = items(6)
            panel.update(items: list, selectedIndex: 0)
            let before = panel.frame
            panel.update(items: list, selectedIndex: 0, search: search("w", of: 6))
            let typing = panel.frame
            #expect(typing.minY == before.minY, "it grows upward, and the tiles stay")
            #expect(typing.width == before.width)
            for count in [3, 1, 0] {
                panel.update(items: Array(list.prefix(count)), selectedIndex: 0, search: search("win", of: 6))
                #expect(panel.frame == typing, "\(count) found")
            }
            panel.update(items: list, selectedIndex: 0)
            #expect(panel.frame == before, "the text is gone and so is its room")
        }

        @Test(arguments: AppearanceMode.allCases)
        func noMatchSaysSoWithRoomForItsText(mode: AppearanceMode) {
            let panel = panel(mode)
            panel.update(items: [], selectedIndex: 0, search: search("xyz", of: 1))
            #expect(panel.showsNoMatchForTesting)
            #expect(panel.searchForTesting?.count == "0 of 1")
            #expect(panel.searchFrameForTesting.width >= DesignTokens.searchMinimumContentWidth)
            panel.update(items: items(1), selectedIndex: 0)
            #expect(!panel.showsNoMatchForTesting)
        }

        @Test func theFieldStaysClearOfThePermissionButton() {
            let panel = panel(.windowPreviews)
            panel.update(items: items(1), selectedIndex: 0, search: search("w", of: 1))
            let whole = panel.searchFrameForTesting
            panel.setPreviewPermissionStatus(.denied)
            let button = panel.permissionButtonFrameForTesting
            #expect(!panel.permissionButtonIsHiddenForTesting)
            #expect(!panel.searchFrameForTesting.intersects(button))
            #expect(panel.searchFrameForTesting.minX == whole.minX)
        }

        @Test func anExpandedPreviewKeepsTheField() {
            let panel = panel(.windowPreviews)
            let list = items(3)
            panel.update(items: list, selectedIndex: 0, search: search("w", of: 3))
            panel.showExpandedPreview(id: list[0].id, image: NSImage(size: NSSize(width: 800, height: 500)))
            #expect(panel.searchForTesting?.text == "w")
            #expect(panel.panelBackgroundFrameForTesting.contains(panel.searchFrameForTesting))
        }
    }
}
