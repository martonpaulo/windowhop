import CoreGraphics
import Testing

@testable import WindowHopKit

/// A snapshot fills its preview canvas on 1x and 2x displays alike (#33).
struct PreviewCaptureSizingTests {
    private let ultrawideWindow = CGSize(width: 3440, height: 1415)
    private let canvas = CGSize(width: 188, height: 118)

    /// The regression: a 1x display presented every snapshot at half its canvas.
    /// The expanded preview still fits its window into the target.
    @Test func aNonRetinaFittedCaptureSpansItsCanvas() {
        let pixels = PreviewCaptureSizing.pixelSize(
            windowSize: ultrawideWindow, targetSize: canvas, scale: 1)
        let points = PreviewCaptureSizing.pointSize(pixelSize: pixels, scale: 1)

        #expect(abs(points.width - canvas.width) <= 1)
        #expect(points.height <= canvas.height)
    }

    @Test func aRetinaCaptureHasDoublePixelsAndTheSamePoints() {
        let pixels = PreviewCaptureSizing.pixelSize(
            windowSize: ultrawideWindow, targetSize: canvas, scale: 2)
        let points = PreviewCaptureSizing.pointSize(pixelSize: pixels, scale: 2)

        #expect(abs(pixels.width - canvas.width * 2) <= 1)
        #expect(abs(points.width - canvas.width) <= 1)
    }

    /// The regression: a tile fills its canvas (#127), so a capture sized to fit
    /// it left an ultrawide window 77 px tall in a 118 px card, stretched 1.5x.
    @Test(arguments: [1.0, 2.0])
    func aTileCaptureHasEnoughPixelsToCoverItsCanvas(scale: CGFloat) {
        let pixels = PreviewCaptureSizing.pixelSize(
            windowSize: ultrawideWindow, covering: canvas, scale: scale)
        let points = PreviewCaptureSizing.pointSize(pixelSize: pixels, scale: scale)
        let drawn = PreviewCaptureSizing.filledRect(
            imageSize: points, in: CGRect(origin: .zero, size: canvas))

        #expect(pixels.height >= canvas.height * scale)
        #expect(pixels.width >= canvas.width * scale)
        // presented without being scaled up
        #expect(drawn.width <= points.width + 1)
    }

    @Test func aTallWindowCoversTheCanvasWidth() {
        let pixels = PreviewCaptureSizing.pixelSize(
            windowSize: CGSize(width: 600, height: 1200), covering: canvas, scale: 1)

        #expect(pixels.width >= canvas.width)
        #expect(pixels.height >= canvas.height)
    }

    /// Rounding both sides up made 28% of window sizes one pixel too large on both
    /// (189 px for a 188 px card), so the tile shrank them by 0.995 and resampled
    /// every pixel (#130). The side that sets the scale is exactly the canvas.
    @Test(arguments: [1.0, 2.0])
    func aCoverCaptureIsDrawnAtExactlyItsOwnSize(scale: CGFloat) {
        let box = CGRect(origin: .zero, size: canvas)
        for width in stride(from: 200, through: 3440, by: 7) {
            for height in [300, 777, 1409, 1415, 2000] {
                let window = CGSize(width: width, height: height)
                let pixels = PreviewCaptureSizing.pixelSize(
                    windowSize: window, covering: canvas, scale: scale)
                let points = PreviewCaptureSizing.pointSize(pixelSize: pixels, scale: scale)
                let drawn = PreviewCaptureSizing.filledRect(imageSize: points, in: box)

                #expect(
                    pixels.width == canvas.width * scale || pixels.height == canvas.height * scale,
                    "\(window) at \(scale)x -> \(pixels)")
                #expect(drawn.size == points, "\(window) at \(scale)x is resampled")
            }
        }
    }

    @Test func aTinyWindowIsCapturedAtNoMoreThanTwiceItsSize() {
        let pixels = PreviewCaptureSizing.pixelSize(
            windowSize: CGSize(width: 20, height: 10), targetSize: canvas, scale: 2)

        #expect(pixels == CGSize(width: 40, height: 20))
    }

    @Test func aTinyWindowIsCoveredAtNoMoreThanTwiceItsSize() {
        let pixels = PreviewCaptureSizing.pixelSize(
            windowSize: CGSize(width: 20, height: 10), covering: canvas, scale: 2)

        #expect(pixels == CGSize(width: 40, height: 20))
    }

    @Test func anEmptyWindowStillGetsAValidCaptureSize() {
        let pixels = PreviewCaptureSizing.pixelSize(
            windowSize: .zero, targetSize: canvas, scale: 2)
        let covering = PreviewCaptureSizing.pixelSize(
            windowSize: .zero, covering: canvas, scale: 2)

        #expect(pixels == CGSize(width: 1, height: 1))
        #expect(covering == CGSize(width: 1, height: 1))
    }

    /// Any snapshot covers the whole canvas, centred; the canvas clips the rest (#127).
    @Test(arguments: [
        CGSize(width: 94, height: 59), CGSize(width: 3440, height: 1440),
        CGSize(width: 100, height: 900), CGSize(width: 4, height: 4),
        CGSize(width: 188, height: 309), CGSize(width: 188.6, height: 118),
    ])
    func aSnapshotCoversTheCanvas(imageSize: CGSize) {
        let box = CGRect(origin: CGPoint(x: 8, y: 30), size: canvas)
        let filled = PreviewCaptureSizing.filledRect(imageSize: imageSize, in: box)

        #expect(filled.insetBy(dx: -0.01, dy: -0.01).contains(box))
        // centred to the nearest whole point, so it lands on whole pixels (#130)
        #expect(abs(filled.midX - box.midX) <= 0.5)
        #expect(abs(filled.midY - box.midY) <= 0.5)
        #expect(filled.minX == filled.minX.rounded())
        #expect(filled.minY == filled.minY.rounded())
        // one side matches the canvas exactly, so the crop is as small as it can be
        #expect(abs(filled.width - box.width) < 0.01 || abs(filled.height - box.height) < 0.01)
    }

    @Test func noImageFillsTheCanvas() {
        let box = CGRect(origin: .zero, size: canvas)
        #expect(PreviewCaptureSizing.filledRect(imageSize: nil, in: box) == box)
    }

    // MARK: - Fit (#146)

    /// A Fit capture spans the canvas exactly on its limiting side and is drawn
    /// at exactly its own point size, centred on whole points: never resampled
    /// (the #130 contract), over the same sweep as the cover rule.
    @Test(arguments: [1.0, 2.0])
    func aFitCaptureIsDrawnAtExactlyItsOwnSize(scale: CGFloat) {
        let box = CGRect(origin: .zero, size: canvas)
        for width in stride(from: 200, through: 3440, by: 7) {
            for height in [300, 777, 1409, 1415, 2000] {
                let window = CGSize(width: width, height: height)
                let pixels = PreviewCaptureSizing.tilePixelSize(
                    windowSize: window, target: canvas, scale: scale, scaling: .fit)
                let points = PreviewCaptureSizing.pointSize(pixelSize: pixels, scale: scale)
                let drawn = PreviewCaptureSizing.tileRect(imageSize: points, in: box, scaling: .fit)

                #expect(
                    pixels.width == canvas.width * scale || pixels.height == canvas.height * scale,
                    "\(window) at \(scale)x -> \(pixels)")
                #expect(drawn.size == points, "\(window) at \(scale)x is resampled")
                #expect(drawn.minX == drawn.minX.rounded() && drawn.minY == drawn.minY.rounded())
                #expect(box.contains(drawn), "\(window) at \(scale)x spills the canvas")
            }
        }
    }

    @Test func aTinyWindowIsFittedAtNoMoreThanTwiceItsSize() {
        let pixels = PreviewCaptureSizing.pixelSize(
            windowSize: CGSize(width: 20, height: 10), fitting: canvas, scale: 2)

        #expect(pixels == CGSize(width: 40, height: 20))
    }

    /// The whole snapshot lies inside the canvas, keeps its shape, is centred
    /// and spans the canvas on its limiting side; a small one is enlarged (#33).
    @Test(arguments: [
        CGSize(width: 3440, height: 1440), CGSize(width: 600, height: 1600),
        CGSize(width: 500, height: 500), CGSize(width: 40, height: 30), CGSize(width: 4, height: 4),
    ])
    func aFittedSnapshotLiesWholeInsideTheCanvas(imageSize: CGSize) {
        let box = CGRect(origin: CGPoint(x: 8, y: 30), size: canvas)
        let fitted = PreviewCaptureSizing.fittedRect(imageSize: imageSize, in: box)

        #expect(box.insetBy(dx: -0.01, dy: -0.01).contains(fitted))
        #expect(abs(fitted.width / fitted.height - imageSize.width / imageSize.height) < 0.001)
        #expect(abs(fitted.midX - box.midX) <= 0.5)
        #expect(abs(fitted.midY - box.midY) <= 0.5)
        #expect(abs(fitted.width - box.width) < 0.01 || abs(fitted.height - box.height) < 0.01)
    }

    @Test func noImageFitsTheCanvas() {
        let box = CGRect(origin: .zero, size: canvas)
        #expect(PreviewCaptureSizing.fittedRect(imageSize: nil, in: box) == box)
    }

    /// Fill is today's rule, unchanged: the dispatchers equal the cover rule.
    @Test func fillDispatchesToTheCoverRule() {
        let box = CGRect(origin: .zero, size: canvas)
        let window = CGSize(width: 600, height: 1600)
        #expect(
            PreviewCaptureSizing.tilePixelSize(windowSize: window, target: canvas, scale: 2, scaling: .fill)
                == PreviewCaptureSizing.pixelSize(windowSize: window, covering: canvas, scale: 2))
        let image = CGSize(width: 188, height: 501)
        #expect(
            PreviewCaptureSizing.tileRect(imageSize: image, in: box, scaling: .fill)
                == PreviewCaptureSizing.filledRect(imageSize: image, in: box))
        #expect(
            TileCaptureSpec(targetSize: canvas, scaling: .fit).pixelSize(windowSize: window, scale: 1)
                == PreviewCaptureSizing.pixelSize(windowSize: window, fitting: canvas, scale: 1))
    }
}
