import SwiftUI
import WindowHopKit

/// App icon position and size in Settings › Appearance, shown in Window
/// Previews only, under Preview scaling: the badge sits on that canvas (#141).
struct PreviewBadgeControls: View {
    @Bindable var preferences: Preferences

    var body: some View {
        let position = Text("App icon position")
        let detail = Text("Where each preview shows its app's icon.")
        OptionPicker(selection: $preferences.previewBadgePlacement, title: position, detail: detail)
            .pickerStyle(.segmented)
        PointSlider(
            value: $preferences.previewBadgeSize, setting: .previewBadgeSize,
            defaultValue: Preferences.Defaults.previewBadgeSize, title: Text("App icon size"),
            detail: Text(
                Self.sizeDetail(size: preferences.previewBadgeSize, thumbnailWidth: preferences.thumbnailWidth)))
    }

    /// What App icon size means, and the size drawn at the chosen Thumbnail
    /// size, since the slider's value is the size at the default one.
    static func sizeDetail(size: Double, thumbnailWidth: Double) -> String {
        let reference = String(Int(Preferences.Defaults.thumbnailWidth))
        let largest = String(Int(PointSetting.previewBadgeSize.range.upperBound))
        let drawn = String(Int(PreviewBadgeLayout.tileSide(size: size, canvasWidth: thumbnailWidth)))
        return String(
            localized:
                "Its size at the default \(reference) pt thumbnail. It grows and shrinks with the thumbnail, up to \(largest) pt. Now \(drawn) pt.",
            comment:
                "The placeholders are point sizes: the default thumbnail width, the largest icon and the icon drawn now."
        )
    }
}
