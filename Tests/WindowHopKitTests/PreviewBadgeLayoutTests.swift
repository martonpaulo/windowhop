import CoreGraphics
import Testing

@testable import WindowHopKit

/// The Window Previews app badge's one size and placement rule (#141): the
/// size follows the thumbnail in proportion (owner, D3 A), the expanded
/// preview keeps today's 56 pt at the default, and both placements share
/// one frame function.
struct PreviewBadgeLayoutTests {
    @Test func theSizeSettingRunsFrom32To64InOnePointSteps() {
        let size = PointSetting.previewBadgeSize
        #expect(size.range == 32...64)
        #expect(size.step == 1)
        #expect(size.clamped(10, fallback: 48) == 32)
        #expect(size.clamped(90, fallback: 48) == 64)
        #expect(size.range.contains(Preferences.Defaults.previewBadgeSize))
    }

    @Test(arguments: [
        (48.0, 188.0, 48.0), (48.0, 128.0, 33.0), (48.0, 250.0, 64.0), (48.0, 360.0, 64.0),
        (32.0, 128.0, 22.0), (32.0, 188.0, 32.0), (32.0, 360.0, 61.0),
        (64.0, 128.0, 44.0), (64.0, 188.0, 64.0), (64.0, 360.0, 64.0),
    ])
    func theTileBadgeFollowsTheThumbnailWidthUpTo64(size: Double, width: Double, side: Double) {
        #expect(PreviewBadgeLayout.tileSide(size: size, canvasWidth: width) == CGFloat(side))
    }

    @Test func theDefaultsReproduceTodaysBadges() {
        let size = Preferences.Defaults.previewBadgeSize
        #expect(PreviewBadgeLayout.tileSide(size: size, canvasWidth: Preferences.Defaults.thumbnailWidth) == 48)
        #expect(PreviewBadgeLayout.expandedSide(size: size) == 56)
        #expect(Preferences.Defaults.previewBadgePlacement == .bottomRight)
    }

    @Test(arguments: [(32.0, 37.0), (64.0, 75.0)])
    func theExpandedBadgeScalesWithTheSettingOnly(size: Double, side: Double) {
        #expect(PreviewBadgeLayout.expandedSide(size: size) == CGFloat(side))
    }

    /// Bottom right keeps the earlier anchor: the corner overhung by the overlap.
    @Test func bottomRightOverhangsTheCanvasCorner() {
        let canvas = CGRect(x: 12, y: 40, width: 188, height: 118)
        let frame = PreviewBadgeLayout.frame(canvas: canvas, placement: .bottomRight, side: 48, cornerOverlap: 8)
        #expect(frame == CGRect(x: canvas.maxX - 48 + 8, y: canvas.minY - 8, width: 48, height: 48))
    }

    @Test(arguments: [
        CGRect(x: 12, y: 40, width: 128, height: 80), CGRect(x: 12, y: 40, width: 188, height: 118),
        CGRect(x: 12, y: 40, width: 360, height: 225),
    ])
    func centerSitsOnTheCanvasMidpointInsideIt(canvas: CGRect) {
        for size in [32.0, 48.0, 64.0] {
            let side = PreviewBadgeLayout.tileSide(size: size, canvasWidth: canvas.width)
            let frame = PreviewBadgeLayout.frame(canvas: canvas, placement: .center, side: side, cornerOverlap: 8)
            #expect(frame.midX == canvas.midX && frame.midY == canvas.midY)
            #expect(canvas.contains(frame), "\(size) pt at \(canvas.width) pt")
        }
    }
}
