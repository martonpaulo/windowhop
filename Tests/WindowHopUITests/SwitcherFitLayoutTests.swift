import AppKit
import Testing
import WindowHopKit
import WindowHopSupport

@testable import WindowHopUI

extension SharedAppState {
    /// Preview scaling Fit on a Window Previews tile (#146): the whole window,
    /// centred in the fixed canvas, the preview surface in the bands, and every
    /// overlay where it is in Fill.
    @MainActor
    struct SwitcherFitLayoutTests {
        private static let sources = [
            NSSize(width: 3440, height: 1440), NSSize(width: 600, height: 1600),
            NSSize(width: 500, height: 500), NSSize(width: 80, height: 60),
        ]

        private func tile(
            _ imageSize: NSSize?, scaling: PreviewScaling, canvasWidth: CGFloat = 188,
            badgeStyle: PreviewBadgeStyle = PreviewBadgeStyle()
        ) -> SwitcherTileView {
            let tile = SwitcherTileView()
            tile.configure(
                item: SwitcherItem(id: "t", window: nil, title: "Window", appName: "App", icon: nil, tabCount: nil),
                mode: .windowPreviews, showTabCounts: false, canvasWidth: canvasWidth,
                previewScaling: scaling, badgeStyle: badgeStyle, preview: imageSize.map(NSImage.init(size:)))
            tile.frame = NSRect(
                origin: .zero,
                size: SwitcherTileView.Metrics.metrics(
                    for: .windowPreviews, showTabCounts: false, canvasWidth: canvasWidth
                ).tileSize)
            tile.layoutSubtreeIfNeeded()
            return tile
        }

        @Test(arguments: [128.0, 188.0, 360.0])
        func everySourceLiesWholeInsideTheCanvas(width: Double) {
            for size in Self.sources {
                let fit = tile(size, scaling: .fit, canvasWidth: width)
                let canvas = fit.previewCanvasFrameForTesting
                let image = fit.previewImageFrameForTesting

                #expect(canvas.insetBy(dx: -0.01, dy: -0.01).contains(image), "\(size) at \(width) pt")
                #expect(abs(image.midX - canvas.midX) <= 0.5 && abs(image.midY - canvas.midY) <= 0.5)
                #expect(abs(image.width - canvas.width) < 0.01 || abs(image.height - canvas.height) < 0.01)
                #expect(fit.previewClipFrameForTesting == canvas)
            }
        }

        /// The canvas, badge, Close, selection plate and clip do not depend on the
        /// scaling: only the snapshot's own frame does.
        @Test func overlaysAreIdenticalInFillAndFit() {
            for size in Self.sources {
                let fill = tile(size, scaling: .fill)
                let fit = tile(size, scaling: .fit)

                #expect(fill.previewCanvasFrameForTesting == fit.previewCanvasFrameForTesting)
                #expect(fill.previewClipFrameForTesting == fit.previewClipFrameForTesting)
                #expect(fill.badgeFrameForTesting == fit.badgeFrameForTesting)
                #expect(fill.closeFrameForTesting == fit.closeFrameForTesting)
                #expect(fill.selectionBackgroundFrameForTesting == fit.selectionBackgroundFrameForTesting)
            }
            #expect(
                tile(Self.sources[1], scaling: .fill).previewImageFrameForTesting
                    != tile(Self.sources[1], scaling: .fit).previewImageFrameForTesting)
        }

        /// The tile's badge, loaded or still a placeholder, is the shared rule's
        /// frame on the canvas at every thumbnail width and both placements (#141).
        @Test(arguments: [128.0, 188.0, 360.0])
        func theBadgeUsesTheSharedRule(width: Double) {
            for placement in PreviewBadgePlacement.allCases {
                for size in [32.0, 48.0, 64.0] {
                    let style = PreviewBadgeStyle(placement: placement, size: size)
                    for source in [Self.sources[0], nil] {
                        let tile = tile(source, scaling: .fill, canvasWidth: width, badgeStyle: style)
                        let canvas = tile.previewCanvasFrameForTesting
                        let expected = PreviewBadgeLayout.frame(
                            canvas: canvas, placement: placement,
                            side: PreviewBadgeLayout.tileSide(size: size, canvasWidth: width),
                            cornerOverlap: DesignTokens.previewOverlayOverlap)
                        #expect(tile.badgeFrameForTesting == expected, "\(placement) \(size) at \(width)")
                    }
                }
            }
        }

        /// The defaults keep the earlier 48 pt bottom-right badge at 188 pt.
        @Test func theDefaultBadgeIsUnchanged() {
            let tile = tile(Self.sources[0], scaling: .fill)
            let canvas = tile.previewCanvasFrameForTesting
            #expect(
                tile.badgeFrameForTesting
                    == NSRect(x: canvas.maxX - 48 + 8, y: canvas.minY - 8, width: 48, height: 48))
        }

        /// The bands show the existing semantic surface, resolved in each
        /// appearance; no new color is added.
        @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
        func theBandsShowThePreviewSurface(appearance: NSAppearance.Name) throws {
            let fit = tile(NSSize(width: 600, height: 1600), scaling: .fit)
            let resolved = try #require(NSAppearance(named: appearance))
            fit.appearance = resolved
            fit.isSelected = true
            fit.isSelected = false

            var expected: CGColor?
            resolved.performAsCurrentDrawingAppearance { expected = DesignTokens.previewSurfaceFill.cgColor }
            #expect(fit.previewSurfaceColorForTesting?.cgColor == expected)
        }
    }
}
