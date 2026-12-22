import AppKit
import Testing
import WindowHopKit
import WindowHopSupport
import WindowHopTestSupport

@testable import WindowHopUI

extension SharedAppState {
    /// The App Icons icon size (#145): the tile and its content area follow
    /// the icon, while text, the Close control and the keycap keep their size.
    @MainActor
    final class AppIconSizeTests {
        private var isolated: IsolatedPreviews!
        private var preferences: Preferences { isolated.preferences }
        private var previews: FakePreviewCache { isolated.previews }

        init() throws {
            isolated = try IsolatedPreviews()
            preferences.appearanceMode = .appIcons
        }

        isolated deinit {
            isolated.remove()
            isolated = nil
        }

        private func item(_ id: String, shortcut: String? = nil) -> SwitcherItem {
            var item = SwitcherItem(
                id: id, window: nil, title: "A window title long enough to wrap \(id)",
                appName: "TestApp", icon: nil, tabCount: 3)
            item.shortcut = shortcut.map { WindowShortcut(keyCode: 40, label: $0) }
            return item
        }

        private func tile(iconSize: CGFloat, showTabCounts: Bool = false, shortcut: String? = nil)
            -> SwitcherTileView
        {
            let tile = SwitcherTileView()
            tile.configure(
                item: item("a", shortcut: shortcut), mode: .appIcons, showTabCounts: showTabCounts,
                canvasWidth: 188, iconSize: iconSize, preview: nil)
            tile.frame = NSRect(
                origin: .zero,
                size: SwitcherTileView.Metrics.appIcons(iconSize: iconSize, showTabCounts: showTabCounts)
                    .tileSize)
            tile.layoutSubtreeIfNeeded()
            return tile
        }

        @Test(arguments: [48.0, 88.0, 128.0])
        func theTileFollowsTheIcon(size: Double) {
            let icon = CGFloat(size)
            for showTabCounts in [false, true] {
                let metrics = SwitcherTileView.Metrics.appIcons(iconSize: icon, showTabCounts: showTabCounts)
                #expect(metrics.tileSize.width == icon + 36)
                #expect(metrics.contentHeight == icon + 4)
                #expect(
                    metrics.tileSize.height
                        == DesignTokens.tileHeight(contentHeight: icon + 4, showMetadata: showTabCounts))
                let tile = tile(iconSize: icon, showTabCounts: showTabCounts)
                #expect(tile.iconFrameForTesting.size == NSSize(width: icon, height: icon))
                #expect(tile.iconFrameForTesting.minX == 18, "8 pt label inset, then 10 pt")
                let titleWidth = max(icon + 20, 84)
                #expect(tile.titleFrameForTesting.width == titleWidth)
                #expect(tile.titleFontForTesting?.pointSize == DesignTokens.titleFontSize)
                if showTabCounts {
                    #expect(tile.metadataFrameForTesting.width == titleWidth)
                    #expect(tile.metadataFontForTesting?.pointSize == DesignTokens.metadataFontSize)
                }
            }
        }

        @Test func theDefaultKeepsTodaysTile() {
            #expect(Preferences.Defaults.iconSize == 88)
            #expect(SwitcherTileView.Metrics.appIcons(showTabCounts: false).tileSize == NSSize(width: 124, height: 156))
            #expect(SwitcherTileView.Metrics.appIcons(showTabCounts: true).tileSize == NSSize(width: 124, height: 173))
            #expect(SwitcherTileView.Metrics.appIcons(showTabCounts: false).contentHeight == 92)
        }

        @Test func windowPreviewsIgnoresTheIconSize() {
            let small = SwitcherTileView.Metrics.metrics(
                for: .windowPreviews, showTabCounts: true, canvasWidth: 188, iconSize: 48)
            let large = SwitcherTileView.Metrics.metrics(
                for: .windowPreviews, showTabCounts: true, canvasWidth: 188, iconSize: 128)
            #expect(small.tileSize == large.tileSize)
            #expect(small.contentHeight == large.contentHeight)
        }

        /// The controller's shared limits and each panel's grid read this.
        @Test func currentMetricsReadTheStoredIconSize() {
            preferences.iconSize = 48
            #expect(SwitcherTileView.Metrics.current(preferences).tileSize.width == 84)
            preferences.appearanceMode = .windowPreviews
            #expect(SwitcherTileView.Metrics.current(preferences).tileSize.width == 204)
        }

        /// On a 1440 × 875 pt visible frame without tab counts.
        @Test(arguments: [(48.0, 12, 5), (88.0, 8, 3), (128.0, 6, 3)])
        func smallerIconsFitMoreTiles(size: Double, columns: Int, rows: Int) {
            let tile = SwitcherTileView.Metrics.appIcons(iconSize: CGFloat(size), showTabCounts: false).tileSize
            let padding = CGFloat(Preferences.Defaults.panelPadding)
            #expect(
                SwitcherGridCapacity.columns(
                    visibleWidth: 1440, tileWidth: tile.width, spacing: DesignTokens.tileSpacing,
                    padding: padding, maxWidthFraction: DesignTokens.panelMaxWidthFraction, tileCount: 100)
                    == columns)
            #expect(
                SwitcherGridCapacity.maxVisibleRows(
                    visibleHeight: 875, tileHeight: tile.height, rowSpacing: DesignTokens.tileRowSpacing,
                    padding: padding, maxHeightFraction: DesignTokens.panelMaxHeightFraction)
                    == rows)
        }

        /// The Close control keeps its 44 pt target inside the window, and the
        /// keycap clears the visible Close circle and the title.
        @Test(arguments: [48.0, 88.0, 128.0])
        func controlsKeepTheirSizeAndRoom(size: Double) throws {
            preferences.iconSize = size
            let panel = SwitcherPanel(preferences: preferences, previews: previews, rasterizableBackground: true)
            panel.update(items: [item("a"), item("b")], selectedIndex: 0)
            let close = try #require(panel.closeFrameForTesting(at: 0))
            let content = try #require(panel.contentView).bounds
            #expect(close.size == NSSize(width: 44, height: 44))
            #expect(content.contains(close), "the Close hit target at \(size) pt")

            let tile = tile(iconSize: CGFloat(size), shortcut: "⌥K")
            let keycap = try #require(tile.keycapFrameForTesting)
            let hit = tile.closeFrameForTesting
            let circle = hit.insetBy(
                dx: (hit.width - DesignTokens.closeButtonVisibleSize) / 2,
                dy: (hit.height - DesignTokens.closeButtonVisibleSize) / 2)
            #expect(!keycap.intersects(circle), "the keycap and the Close circle at \(size) pt")
            #expect(!keycap.intersects(tile.titleFrameForTesting), "the keycap and the title at \(size) pt")
        }

        /// The keycap covers no larger share of the smallest icon than of the
        /// default one, and stays inside the tile (#180).
        @Test func theKeycapCoversNoMoreOfASmallIconThanOfTheDefault() throws {
            func coveredShare(_ size: CGFloat) throws -> CGFloat {
                let tile = tile(iconSize: size, shortcut: "⌥K")
                let keycap = try #require(tile.keycapFrameForTesting)
                let icon = tile.iconFrameForTesting
                #expect(tile.bounds.contains(keycap), "the keycap inside the tile at \(size) pt")
                let covered = keycap.intersection(icon)
                return covered.width * covered.height / (icon.width * icon.height)
            }
            let standard = try coveredShare(CGFloat(Preferences.Defaults.iconSize))
            for size in stride(from: PointSetting.iconSize.range.lowerBound, to: Preferences.Defaults.iconSize, by: 4) {
                let small = try coveredShare(CGFloat(size))
                #expect(small <= standard + 0.001, "\(small) of an icon of \(size) pt, \(standard) of the default")
            }
            #expect(standard > 0)
        }

        /// It moves only sideways: the Settings control sits above the last
        /// tile's top-trailing corner (#180 render).
        @Test func theKeycapKeepsItsHeightAtTheSmallestSize() throws {
            let size = CGFloat(PointSetting.iconSize.range.lowerBound)
            let tile = tile(iconSize: size, shortcut: "⌥K")
            let keycap = try #require(tile.keycapFrameForTesting)
            let content = tile.iconFrameForTesting.insetBy(dx: -10, dy: -2)
            #expect(keycap.maxY == content.maxY - DesignTokens.tileKeycapCanvasInset)
        }

        /// A wide letter stays inside the tile: the last column clips anything
        /// beyond it (#180 render).
        @Test(arguments: ["W", "M", "I"])
        func aWideLetterStaysInsideTheSmallestTile(letter: String) throws {
            let tile = tile(iconSize: CGFloat(PointSetting.iconSize.range.lowerBound), shortcut: "⌥" + letter)
            let keycap = try #require(tile.keycapFrameForTesting)
            #expect(tile.bounds.contains(keycap), "\(letter)")
        }

        @Test func theKeycapStaysAtTheCanvasCornerFromTheDefaultSizeUp() throws {
            for size in [CGFloat(Preferences.Defaults.iconSize), 128] {
                let tile = tile(iconSize: size, shortcut: "⌥K")
                let keycap = try #require(tile.keycapFrameForTesting)
                let content = tile.iconFrameForTesting.insetBy(dx: -10, dy: -2)
                #expect(keycap.maxX == content.maxX - DesignTokens.tileKeycapCanvasInset, "\(size) pt")
                #expect(keycap.maxY == content.maxY - DesignTokens.tileKeycapCanvasInset, "\(size) pt")
            }
        }

        /// A pooled tile takes the new size instead of keeping its old metrics.
        @Test func anIconSizeChangeReconfiguresEveryTile() throws {
            let panel = SwitcherPanel(preferences: preferences, previews: previews, rasterizableBackground: true)
            panel.update(items: [item("a")], selectedIndex: 0)
            preferences.iconSize = 48
            panel.update(items: [item("a")], selectedIndex: 0)
            #expect(try #require(panel.tileForTesting(at: 0)).iconFrameForTesting.width == 48)
        }

        /// "Downloads" read "Downl…" at 48 pt, beside empty space.
        @Test func aCommonWordFitsAtTheSmallestSize() {
            let width = tile(iconSize: 48).titleFrameForTesting.width
            for word in ["Downloads", "Documents"] {
                #expect(SwitcherTileView.visibleTitle(word, truncation: .end, width: width) == word)
            }
            #expect(SwitcherTileView.visibleTitle("Downloads", truncation: .end, width: 68) != "Downloads")
        }

        @Test func theLabelIsUnchangedAtTheSmallestSize() {
            #expect(tile(iconSize: 48).accessibilityLabel() == tile(iconSize: 88).accessibilityLabel())
        }
    }
}
