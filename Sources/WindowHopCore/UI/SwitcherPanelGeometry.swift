import AppKit

/// The switcher panel's tile grid and outer size, shared by the panel and the
/// Settings › Appearance miniature so both draw the same layout (#142).
///
/// Tiles wrap into rows; a partial row is centered, like the native switcher.
/// `tileFrames` are in grid coordinates: origin at the bottom-left of the full
/// grid, y up, the first row on top. The panel adds its padding on all four
/// sides around the visible rows.
struct SwitcherPanelGeometry: Equatable {
    let gridSize: NSSize
    let visibleGridHeight: CGFloat
    let panelSize: NSSize
    let tileFrames: [NSRect]

    init(
        tileSize: NSSize,
        tileCount: Int,
        columns: Int,
        maxVisibleRows: Int,
        padding: CGFloat,
        spacing: CGFloat = DesignTokens.tileSpacing,
        rowSpacing: CGFloat = DesignTokens.tileRowSpacing
    ) {
        let columns = max(1, columns)
        let rows = tileCount == 0 ? 1 : Int(ceil(Double(tileCount) / Double(columns)))
        let visibleColumns = min(tileCount, columns)
        let gridWidth =
            CGFloat(visibleColumns) * tileSize.width
            + CGFloat(max(0, visibleColumns - 1)) * spacing
        func height(ofRows count: Int) -> CGFloat {
            CGFloat(count) * tileSize.height + CGFloat(max(0, count - 1)) * rowSpacing
        }
        gridSize = NSSize(width: gridWidth, height: height(ofRows: rows))
        visibleGridHeight = height(ofRows: min(rows, max(1, maxVisibleRows)))
        panelSize = NSSize(
            width: gridWidth + padding * 2,
            height: visibleGridHeight + padding * 2)
        tileFrames = (0..<tileCount).map { index in
            let column = index % columns
            let row = index / columns
            let tilesInRow = min(columns, tileCount - row * columns)
            let rowWidth =
                CGFloat(tilesInRow) * tileSize.width
                + CGFloat(max(0, tilesInRow - 1)) * spacing
            let rowOffset = (gridWidth - rowWidth) / 2
            return NSRect(
                x: rowOffset + CGFloat(column) * (tileSize.width + spacing),
                y: CGFloat(rows - 1 - row) * (tileSize.height + rowSpacing),
                width: tileSize.width, height: tileSize.height)
        }
    }
}
