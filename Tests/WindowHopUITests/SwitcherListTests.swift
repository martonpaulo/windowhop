import AppKit
import Testing
import WindowHopKit
import WindowHopSupport
import WindowHopTestSupport

@testable import WindowHopUI

extension SharedAppState {
    /// The List style (#147): one row per window in one column, a fixed
    /// readable width, rows that scroll, and Close inside the row.
    @Suite(.needsDisplay)
    @MainActor
    final class SwitcherListTests {
        private var isolated: IsolatedPreviews!
        private var preferences: Preferences { isolated.preferences }

        init() throws {
            isolated = try IsolatedPreviews()
            preferences.appearanceMode = .list
        }

        isolated deinit {
            isolated.remove()
            isolated = nil
        }

        private func item(_ id: String, title: String? = nil, tabs: Int? = nil) -> SwitcherItem {
            SwitcherItem(
                id: id, window: nil, title: title ?? "Window \(id)",
                appName: "TestApp", icon: nil, tabCount: tabs)
        }

        private func items(_ count: Int) -> [SwitcherItem] {
            (0..<count).map { item("w\($0)") }
        }

        private func panel() -> SwitcherPanel {
            SwitcherPanel(preferences: preferences, previews: isolated.previews, rasterizableBackground: true)
        }

        private func row(
            _ item: SwitcherItem, showTabCounts: Bool = false, width: CGFloat? = nil
        ) -> SwitcherTileView {
            let tile = SwitcherTileView()
            tile.configure(
                item: item, mode: .list, showTabCounts: showTabCounts, canvasWidth: 188, preview: nil)
            let size = SwitcherTileView.Metrics.list.tileSize
            tile.frame = NSRect(origin: .zero, size: NSSize(width: width ?? size.width, height: size.height))
            tile.layoutSubtreeIfNeeded()
            return tile
        }

        @Test func aRowHoldsItsPartsWithoutOverlapOnOneLine() {
            let tile = row(
                item("a", title: String(repeating: "A long window title ", count: 10), tabs: 4), showTabCounts: true)
            let bounds = tile.bounds
            let icon = tile.iconFrameForTesting
            let title = tile.titleFrameForTesting
            let tabs = tile.metadataFrameForTesting
            for frame in [icon, title, tabs] {
                #expect(bounds.contains(frame))
            }
            #expect(icon.maxX <= title.minX)
            #expect(title.maxX <= tabs.minX)
            #expect(tabs.maxX <= bounds.maxX - DesignTokens.listRowHorizontalInset - DesignTokens.listKeycapSlotWidth)
            #expect(title.height < DesignTokens.titleFontSize * 2, "one line")
            #expect(tile.toolTip != nil, "a cut title shows in full on hover")
            #expect(tabs.width >= ceil(tile.metadataCellWidthForTesting), "the tab count is never cut")
            #expect(abs(tile.titleBaselineForTesting - tile.metadataBaselineForTesting) < 0.5, "one baseline")
            #expect(!tile.showsPreviewImage)
        }

        /// The keycap slot is always reserved, so a letter never moves the title.
        @Test func theTitleIsAsWideWithOrWithoutATabCountElsewhere() {
            let plain = row(item("a"), showTabCounts: true)
            let other = row(item("b"), showTabCounts: false)
            #expect(plain.titleFrameForTesting == other.titleFrameForTesting)
        }

        @Test func closeCoversTheIconInsideTheRow() {
            let tile = row(item("a"))
            tile.prepareCloseControlForRendering(visible: true)
            tile.layoutSubtreeIfNeeded()
            let close = tile.closeFrameForTesting
            #expect(tile.bounds.contains(close))
            #expect(close.midX == tile.iconFrameForTesting.midX)
            #expect(close.midY == tile.iconFrameForTesting.midY)
            // a click beside the small Close circle still reaches the row
            #expect(close.width == DesignTokens.listCloseHitSize)
            #expect(tile.closeControlHitTest(NSPoint(x: close.maxX + 2, y: close.midY)) == nil)
        }

        /// Close is destructive, so it turns red under the pointer, in every
        /// style, and back when the pointer leaves.
        @Test func closeTurnsRedUnderThePointer() {
            for mode in AppearanceMode.allCases {
                let tile = SwitcherTileView()
                tile.configure(item: item("a"), mode: mode, showTabCounts: false, canvasWidth: 188, preview: nil)
                #expect(tile.closeCircleColorForTesting == DesignTokens.overlayCircleColor, "\(mode)")
                tile.setCloseHoverForTesting(true)
                #expect(tile.closeCircleColorForTesting == DesignTokens.overlayDestructiveCircleColor, "\(mode)")
                tile.resetHoverState()
                #expect(tile.closeCircleColorForTesting == DesignTokens.overlayCircleColor, "\(mode)")
            }
        }

        /// Hover shows Close, never a second grey bar beside the selection.
        @Test func hoverAddsNoPlateToAnUnselectedRow() {
            let tile = row(item("a"))
            tile.prepareCloseControlForRendering(visible: true)
            #expect(tile.selectionBackgroundAlphaForTesting == 0)
            tile.isSelected = true
            #expect(tile.selectionBackgroundAlphaForTesting > 0)
        }

        @Test func everyRowHasOneHeightAndWidthInOneColumn() throws {
            let panel = panel()
            panel.update(items: items(5), selectedIndex: 0)
            #expect(panel.columnsPerRow == 1)
            let first = try #require(panel.tileFrameForTesting(at: 0))
            for index in 1..<5 {
                let frame = try #require(panel.tileFrameForTesting(at: index))
                #expect(frame.size == first.size)
                #expect(frame.minX == first.minX)
                #expect(frame.maxY < first.minY, "row \(index) is below the first")
            }
            #expect(panel.documentSizeForTesting.height == panel.visibleDocumentRectForTesting.height, "5 rows fit")
            panel.show(items: items(5), selectedIndex: 0, presentationMode: .persistent)
            #expect(!panel.flashedScrollers)
            panel.hide()
        }

        /// The width comes from a fixed readable text, never the titles.
        @Test func thePanelWidthDoesNotFollowTheTitles() {
            let panel = panel()
            panel.update(items: [item("a", title: "a")], selectedIndex: 0)
            let short = panel.frame.width
            panel.update(items: [item("a", title: String(repeating: "Long ", count: 60))], selectedIndex: 0)
            #expect(panel.frame.width == short)
            panel.hide()
        }

        @Test func manyRowsScrollFromTheTopAndKeepTheSelectionVisible() throws {
            let panel = panel()
            panel.update(items: items(120), selectedIndex: 0)
            let visible = panel.visibleDocumentRectForTesting
            #expect(panel.documentSizeForTesting.height > visible.height)
            let first = try #require(panel.tileFrameForTesting(at: 0))
            #expect(visible.contains(first), "the list starts at the first row")
            panel.show(items: items(120), selectedIndex: 0, presentationMode: .persistent)
            #expect(panel.flashedScrollers, "the hidden overlay scroller says more rows follow")
            panel.select(60)
            let selected = try #require(panel.tileFrameForTesting(at: 60))
            #expect(panel.visibleDocumentRectForTesting.contains(selected))
            panel.hide()
        }

        @Test(arguments: [8.0, 40.0])
        func paddingSurroundsTheRows(padding: Double) throws {
            preferences.panelPadding = padding
            let panel = panel()
            panel.update(items: items(3), selectedIndex: 0)
            let background = panel.panelBackgroundFrameForTesting
            let grid = panel.gridFrameForTesting
            let first = try #require(panel.tileFrameForTesting(at: 0))
            #expect(grid.minX + first.minX == CGFloat(padding))
            #expect(background.width == first.width + CGFloat(padding) * 2)
            #expect(background.height == grid.height + CGFloat(padding) * 2)
            panel.hide()
        }

        @Test func listHidesThePermissionButton() {
            let panel = panel()
            panel.update(items: items(2), selectedIndex: 0)
            panel.setPreviewPermissionStatus(.denied)
            #expect(panel.permissionButtonIsHiddenForTesting)
            panel.hide()
        }

        /// Mirrored panels on displays of different widths show one row width.
        @Test func mirroredPanelsShareTheNarrowestRowWidth() throws {
            let group = SwitcherPanelGroup(preferences: preferences, previews: isolated.previews)
            defer { group.hide() }
            let screen = try #require(NSScreen.screens.first)
            let narrow = NSRect(x: 0, y: 0, width: 700, height: screen.visibleFrame.height)
            let targets = [screen.visibleFrame, narrow].enumerated().map { index, frame in
                (
                    descriptor: DisplayDescriptor(
                        id: "d\(index)", name: "D\(index)", visibleFrame: frame, backingScale: 2),
                    screen: screen
                )
            }
            group.prepare(for: targets, tileCount: 3, metrics: .current(preferences))
            group.show(items: items(3), selectedIndex: 0, presentationMode: .persistent)
            let widths = try (0..<2).map { index in
                try #require(group.panelForTesting(at: index)?.tileFrameForTesting(at: 0)).width
            }
            #expect(widths[0] == widths[1])
            #expect(widths[0] <= 700 * DesignTokens.panelMaxWidthFraction - CGFloat(preferences.panelPadding) * 2)
        }

        /// Each row is one button element with the tile's label and Close action.
        @Test func aRowReadsLikeATile() {
            let item = item("a", tabs: 3)
            let tile = row(item, showTabCounts: true)
            #expect(tile.isAccessibilityElement())
            #expect(tile.accessibilityRole() == .button)
            #expect(
                tile.accessibilityLabel()
                    == SwitcherTileView.accessibilityText(for: item, showTabCounts: true))
            #expect(tile.accessibilityCustomActions()?.map(\.name) == ["Close Window"])
        }
    }
}
