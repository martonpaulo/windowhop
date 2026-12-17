import AppKit
import Testing
import WindowHopCore
import WindowHopKit
import WindowHopSupport
import WindowHopTestSupport

@testable import WindowHopCapture
@testable import WindowHopUI

extension SharedAppState {
    /// The cache keeps the canvas size each snapshot was captured for, so a
    /// Thumbnail size change never shows an old, smaller image stretched (#140).
    @MainActor
    final class PreviewCacheSizeTests {
        private var isolated: IsolatedPreviews!
        private var previews: PreviewProvider { isolated.previews }

        init() throws {
            isolated = try IsolatedPreviews()
        }

        isolated deinit {
            previews.evictAll()
            isolated.remove()
            isolated = nil
        }

        private let small = SwitcherPanel.previewContentSize(canvasWidth: 188)
        private let large = SwitcherPanel.previewContentSize(canvasWidth: 360)
        private var smallFill: TileCaptureSpec { TileCaptureSpec(targetSize: small, scaling: .fill) }
        private var smallFit: TileCaptureSpec { TileCaptureSpec(targetSize: small, scaling: .fit) }
        private var largeFill: TileCaptureSpec { TileCaptureSpec(targetSize: large, scaling: .fill) }

        @Test func aSnapshotIsReturnedOnlyForItsOwnSize() {
            let image = NSImage(size: small)
            previews.storeForTesting(image, for: "a", spec: smallFill)

            #expect(previews.cachedPreview(for: "a", spec: smallFill) === image)
        }

        @Test func aSnapshotOfAnotherSizeIsNotShownAndIsDropped() {
            previews.storeForTesting(NSImage(size: small), for: "a", spec: smallFill)

            #expect(previews.cachedPreview(for: "a", spec: largeFill) == nil)
            #expect(previews.cachedPreview(for: "a", spec: smallFill) == nil, "the stale entry stayed cached")
        }

        /// A tile pulled from the cache after the width changed shows its
        /// skeleton, never the smaller image.
        @Test func aPanelAtANewWidthDoesNotShowTheOldSnapshot() {
            isolated.preferences.appearanceMode = .windowPreviews
            previews.storeForTesting(NSImage(size: small), for: "a", spec: smallFill)
            isolated.preferences.thumbnailWidth = 360
            let panel = SwitcherPanel(
                preferences: isolated.preferences, previews: previews, rasterizableBackground: true)

            panel.update(
                items: [SwitcherItem(id: "a", window: nil, title: "A", appName: "App", icon: nil, tabCount: nil)],
                selectedIndex: 0)

            #expect(!panel.tileShowsPreviewForTesting(at: 0))
        }

        /// A snapshot captured for Fill is never drawn in Fit at the same size,
        /// and the stale entry is dropped (#146).
        @Test func aSnapshotOfTheOtherScalingIsNotShownAndIsDropped() {
            previews.storeForTesting(NSImage(size: small), for: "a", spec: smallFill)

            #expect(previews.cachedPreview(for: "a", spec: smallFit) == nil)
            #expect(previews.cachedPreview(for: "a", spec: smallFill) == nil, "the stale entry stayed cached")
        }

        /// A panel whose scaling changed shows the skeleton, never the old image,
        /// and the spec it looks up follows the setting.
        @Test func aPanelAfterAScalingChangeDoesNotShowTheOldSnapshot() {
            isolated.preferences.appearanceMode = .windowPreviews
            previews.storeForTesting(NSImage(size: small), for: "a", spec: smallFill)
            isolated.preferences.previewScaling = .fit
            #expect(SwitcherPanel.tileCaptureSpec(isolated.preferences) == smallFit)
            let panel = SwitcherPanel(
                preferences: isolated.preferences, previews: previews, rasterizableBackground: true)

            panel.update(
                items: [SwitcherItem(id: "a", window: nil, title: "A", appName: "App", icon: nil, tabCount: nil)],
                selectedIndex: 0)

            #expect(!panel.tileShowsPreviewForTesting(at: 0))
        }

        /// A 360 pt thumbnail on a Retina display is captured at twice its
        /// points, not upscaled from the 188 pt raster.
        @Test func theCaptureTargetFollowsTheWidthAndTheBackingScale() {
            #expect(large == NSSize(width: 360, height: 225))
            let pixels = PreviewCaptureSizing.pixelSize(
                windowSize: CGSize(width: 1440, height: 900), covering: large, scale: 2)
            #expect(pixels.width >= 720)
            #expect(pixels.height >= 450)
        }
    }
}
