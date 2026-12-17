import CoreGraphics
import Testing
import WindowHopKit
import WindowHopTestSupport

@testable import WindowHopUI

extension SharedAppState {
    /// Settings › Appearance shows each style's own size control (#140, #145).
    @MainActor
    struct AppearanceSizeControlTests {
        @Test func appIconsShowsIconSizeAndWindowPreviewsThumbnailSize() throws {
            let icons = try #require(StyleSizeControl(mode: .appIcons))
            #expect(icons == .iconSize)
            #expect(icons.title == "Icon size")
            #expect(icons.setting == .iconSize)
            let previews = try #require(StyleSizeControl(mode: .windowPreviews))
            #expect(previews == .thumbnailWidth)
            #expect(previews.title == "Thumbnail size")
            #expect(previews.setting == .thumbnailWidth)
        }

        /// List rows have a fixed size, so List shows no size slider (#147).
        @Test func listHasNoSizeControl() {
            #expect(StyleSizeControl(mode: .list) == nil)
        }

        /// The slider drives the chosen style's own stored value.
        @Test func eachControlWritesItsOwnValue() throws {
            let isolated = try IsolatedPreviews()
            defer { isolated.remove() }
            StyleSizeControl.iconSize.binding(isolated.preferences).wrappedValue = 60
            StyleSizeControl.thumbnailWidth.binding(isolated.preferences).wrappedValue = 300
            #expect(isolated.preferences.iconSize == 60)
            #expect(isolated.preferences.thumbnailWidth == 300)
        }

        /// Each slider's one tick sits at its `Preferences.Defaults` value,
        /// inside its bounds (#181).
        @Test func eachSliderMarksItsDefault() {
            #expect(StyleSizeControl.iconSize.defaultValue == Preferences.Defaults.iconSize)
            #expect(StyleSizeControl.thumbnailWidth.defaultValue == Preferences.Defaults.thumbnailWidth)
            for control in [StyleSizeControl.iconSize, .thumbnailWidth] {
                #expect(control.setting.range.contains(control.defaultValue))
            }
            #expect(PointSetting.panelPadding.range.contains(Preferences.Defaults.panelPadding))
        }

        /// The slider's visible text and its accessibility value are one string.
        @Test func theValueReadsInPoints() {
            #expect(PointSlider.points(48) == "48 pt")
            #expect(PointSlider.points(128) == "128 pt")
        }

        /// The miniature's tiles follow the icon size, at one scale up to the
        /// default and smaller only as far as a larger icon needs.
        @Test func theMiniatureFollowsTheIconSize() throws {
            func tileWidth(_ iconSize: Double) throws -> CGFloat {
                let layout = PanelSpacingPreview.layout(
                    mode: .appIcons, showTabCounts: false, padding: 16, canvasWidth: 188, iconSize: iconSize)
                return try #require(layout.tileFrames.first).width / layout.scale
            }
            #expect(try tileWidth(48) == 84)
            #expect(try tileWidth(88) == 124)
            #expect(try tileWidth(128) == 164)
        }

        /// The icon size outlives a switch to Window Previews and back.
        @Test func theIconSizeIsKeptWhileWindowPreviewsIsSelected() throws {
            let isolated = try IsolatedPreviews()
            defer { isolated.remove() }
            let preferences = isolated.preferences
            preferences.iconSize = 60
            preferences.appearanceMode = .windowPreviews
            preferences.appearanceMode = .appIcons
            #expect(preferences.iconSize == 60)
        }

        /// App icon size says what it means and the size drawn now, which the
        /// thumbnail scales (#141).
        @Test func appIconSizeNamesTheSizeDrawnNow() {
            let atDefault = PreviewBadgeControls.sizeDetail(size: 48, thumbnailWidth: 188)
            #expect(
                atDefault.contains("default 188 pt") && atDefault.contains("up to 64 pt")
                    && atDefault.hasSuffix("Now 48 pt."))
            #expect(PreviewBadgeControls.sizeDetail(size: 48, thumbnailWidth: 128).hasSuffix("Now 33 pt."))
            #expect(PreviewBadgeControls.sizeDetail(size: 32, thumbnailWidth: 360).hasSuffix("Now 61 pt."))
        }
    }
}
