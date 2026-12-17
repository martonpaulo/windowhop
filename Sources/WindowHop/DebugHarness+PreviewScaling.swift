import AppKit
import WindowHopCapture
import WindowHopKit
import WindowHopUI

extension DebugHarness {
    /// Preview scaling Fit renders (#146): `switcher-previews-fit-{light,dark}` at the
    /// default Thumbnail size and `-light-128`, `-light-360` at its bounds. Returns
    /// how many panels it started; each calls `finishOne` once written.
    static func renderFitPreviews(
        write: @escaping (NSView, String) -> Void, finishOne: @escaping () -> Void
    ) -> Int {
        var started = 0
        // a wide, a tall and a tiny window drawn whole,
        // each image the size a Fit capture of that window would have at 1x
        let fitVariants: [(String, NSAppearance.Name, Double)] = [
            ("light", .aqua, Preferences.Defaults.thumbnailWidth),
            ("dark", .darkAqua, Preferences.Defaults.thumbnailWidth),
            (
                "light-\(Int(PointSetting.thumbnailWidth.range.lowerBound))", .aqua,
                PointSetting.thumbnailWidth.range.lowerBound
            ),
            (
                "light-\(Int(PointSetting.thumbnailWidth.range.upperBound))", .aqua,
                PointSetting.thumbnailWidth.range.upperBound
            ),
        ]
        for (suffix, appearanceName, width) in fitVariants {
            let fitSuite = preferencesSuiteName + ".PreviewsFit-" + suffix
            let fitPreferences = makePreferences(suite: fitSuite)
            fitPreferences.appearanceMode = .windowPreviews
            fitPreferences.previewScaling = .fit
            fitPreferences.thumbnailWidth = width
            let fitPanel = SwitcherPanel(
                preferences: fitPreferences,
                previews: PreviewProvider(preferences: fitPreferences),
                rasterizableBackground: true)
            fitPanel.appearance = NSAppearance(named: appearanceName)
            let fitItems = Array(demoItems().prefix(3))
            fitPanel.sharedColumnLimit = fitItems.count
            fitPanel.show(items: fitItems, selectedIndex: 0, presentationMode: .persistent)
            started += 1
            let spec = SwitcherPanel.tileCaptureSpec(fitPreferences)
            let windows = [
                NSSize(width: 3440, height: 1440), NSSize(width: 600, height: 1600),
                NSSize(width: 80, height: 60),
            ]
            for (index, (item, window)) in zip(fitItems, windows).enumerated() {
                let size = spec.pixelSize(windowSize: window, scale: 1)
                fitPanel.updatePreview(id: item.id, image: syntheticWindowImage(size: size, seed: index))
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                fitPanel.prepareCloseForRendering(at: 1)
                if let contentView = fitPanel.contentView {
                    write(contentView, "switcher-previews-fit-\(suffix)")
                }
                fitPanel.hide()
                UserDefaults.standard.removePersistentDomain(forName: fitSuite)
                finishOne()
            }
        }
        return started
    }
}
