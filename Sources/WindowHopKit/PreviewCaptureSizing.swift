import CoreGraphics

/// How large a window capture is, in pixels and in points (#33).
///
/// A capture is requested in pixels for the display's backing scale and must be
/// presented at those pixels divided by that same scale. Presenting it at a fixed
/// half size assumed every display is Retina, so on a 1x display each snapshot
/// drew at half its canvas.
public enum PreviewCaptureSizing {
    /// Pixel dimensions that fit a window into `targetSize` points at `scale`,
    /// keeping the window's aspect ratio and never exceeding twice its own size.
    /// For the expanded preview, which shows the whole window.
    public static func pixelSize(windowSize: CGSize, targetSize: CGSize, scale: CGFloat) -> CGSize {
        guard windowSize.width > 0, windowSize.height > 0 else { return CGSize(width: 1, height: 1) }
        return scaled(
            windowSize,
            by: min(
                targetSize.width * scale / windowSize.width,
                targetSize.height * scale / windowSize.height),
            rounding: .down)
    }

    /// Pixel dimensions that cover `targetSize` points at `scale`: the size a
    /// tile draws after `filledRect`, so its snapshot is never scaled up. A fitted
    /// capture of a 2.4:1 window was 77 px tall in a 118 px card and drew 1.5x
    /// enlarged and blurred on a 1x ultrawide display (#127).
    public static func pixelSize(windowSize: CGSize, covering targetSize: CGSize, scale: CGFloat) -> CGSize {
        guard windowSize.width > 0, windowSize.height > 0 else { return CGSize(width: 1, height: 1) }
        let byWidth = targetSize.width * scale / windowSize.width
        let byHeight = targetSize.height * scale / windowSize.height
        guard max(byWidth, byHeight) < 2 else { return scaled(windowSize, by: 2, rounding: .up) }
        // The side that sets the scale is exactly the canvas and only the other side
        // rounds up. Rounding both up made 28% of window sizes a pixel too large on
        // both sides, so the tile shrank them by 0.995 and resampled every pixel (#130).
        return byWidth >= byHeight
            ? CGSize(
                width: targetSize.width * scale,
                height: max(1, (windowSize.height * byWidth).rounded(.up)))
            : CGSize(
                width: max(1, (windowSize.width * byHeight).rounded(.up)),
                height: targetSize.height * scale)
    }

    /// Pixel dimensions that fit `targetSize` points at `scale`, for a Fit tile
    /// (#146): the limiting side is exactly the canvas and only the other side
    /// rounds down, mirroring the cover rule, so `fittedRect` draws the capture at
    /// exactly its own size (#130). Never more than twice the window's own size.
    public static func pixelSize(windowSize: CGSize, fitting targetSize: CGSize, scale: CGFloat) -> CGSize {
        guard windowSize.width > 0, windowSize.height > 0 else { return CGSize(width: 1, height: 1) }
        let byWidth = targetSize.width * scale / windowSize.width
        let byHeight = targetSize.height * scale / windowSize.height
        guard min(byWidth, byHeight) < 2 else { return scaled(windowSize, by: 2, rounding: .down) }
        return byWidth <= byHeight
            ? CGSize(
                width: targetSize.width * scale,
                height: max(1, (windowSize.height * byWidth).rounded(.down)))
            : CGSize(
                width: max(1, (windowSize.width * byHeight).rounded(.down)),
                height: targetSize.height * scale)
    }

    /// The capture size for a tile drawn with `scaling`.
    public static func tilePixelSize(
        windowSize: CGSize, target: CGSize, scale: CGFloat, scaling: PreviewScaling
    ) -> CGSize {
        switch scaling {
        case .fill: return pixelSize(windowSize: windowSize, covering: target, scale: scale)
        case .fit: return pixelSize(windowSize: windowSize, fitting: target, scale: scale)
        }
    }

    /// The frame a tile draws an image of `imageSize` in with `scaling`. With
    /// `tilePixelSize`, the only rule the tile and the capture share, so the
    /// capture size and the draw size cannot disagree.
    public static func tileRect(imageSize: CGSize?, in canvas: CGRect, scaling: PreviewScaling) -> CGRect {
        switch scaling {
        case .fill: return filledRect(imageSize: imageSize, in: canvas)
        case .fit: return fittedRect(imageSize: imageSize, in: canvas)
        }
    }

    /// A fit rounds down so it never spills its target; a cover rounds up so it
    /// never falls a pixel short of its canvas.
    private static func scaled(
        _ windowSize: CGSize, by factor: CGFloat, rounding: FloatingPointRoundingRule
    ) -> CGSize {
        let factor = min(factor, 2)
        return CGSize(
            width: max(1, (windowSize.width * factor).rounded(rounding)),
            height: max(1, (windowSize.height * factor).rounded(rounding)))
    }

    /// The point size to present a capture of `pixelSize` taken for `scale`.
    public static func pointSize(pixelSize: CGSize, scale: CGFloat) -> CGSize {
        let scale = max(1, scale)
        return CGSize(width: pixelSize.width / scale, height: pixelSize.height / scale)
    }

    /// The frame that covers `canvas` with an image of `imageSize`, centred and
    /// scaled up or down (aspect-fill). The canvas's rounded shape clips the
    /// overflow, so a card is always full: the owner chose a few cropped pixels
    /// over a snapshot floating inside its card (#127, superseding #33's fit).
    public static func filledRect(imageSize: CGSize?, in canvas: CGRect) -> CGRect {
        guard let imageSize, imageSize.width > 0, imageSize.height > 0 else { return canvas }
        let scale = max(canvas.width / imageSize.width, canvas.height / imageSize.height)
        let filled = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        // A whole-point origin: centring an odd overflow put the image on a half
        // pixel (y = -95.5 for a 309 px capture in a 118 pt canvas), and a 1x
        // display then blended every row with its neighbour (#130). The nearest
        // whole point still covers the canvas: it moves by at most half the overflow.
        return CGRect(
            x: (canvas.midX - filled.width / 2).rounded(),
            y: (canvas.midY - filled.height / 2).rounded(),
            width: filled.width, height: filled.height)
    }

    /// The frame that shows a whole image of `imageSize` inside `canvas`, centred
    /// and scaled up or down to span the canvas on its limiting side (aspect-fit,
    /// the rule #33 shipped). The preview surface shows in the unused bands, and
    /// the origin is on whole points, as in `filledRect` (#130).
    public static func fittedRect(imageSize: CGSize?, in canvas: CGRect) -> CGRect {
        guard let imageSize, imageSize.width > 0, imageSize.height > 0 else { return canvas }
        let scale = min(canvas.width / imageSize.width, canvas.height / imageSize.height)
        let fitted = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (canvas.midX - fitted.width / 2).rounded(),
            y: (canvas.midY - fitted.height / 2).rounded(),
            width: fitted.width, height: fitted.height)
    }
}

/// What a tile capture was taken for: the canvas size and the scaling (#140,
/// #146). The cache returns a snapshot only for an equal spec, so a capture
/// for one canvas width or scaling is never drawn in another.
public struct TileCaptureSpec: Equatable, Sendable {
    public let targetSize: CGSize
    public let scaling: PreviewScaling

    public init(targetSize: CGSize, scaling: PreviewScaling) {
        self.targetSize = targetSize
        self.scaling = scaling
    }

    public func pixelSize(windowSize: CGSize, scale: CGFloat) -> CGSize {
        PreviewCaptureSizing.tilePixelSize(
            windowSize: windowSize, target: targetSize, scale: scale, scaling: scaling)
    }
}
