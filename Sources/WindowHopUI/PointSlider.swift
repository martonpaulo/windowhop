import SwiftUI
import WindowHopKit

/// One bounded length in points: its name, description and value, then a
/// slider between the bounds with one tick at the default (#181). VoiceOver
/// hears the slider alone, with the same name, value and description.
struct PointSlider: View {
    @Binding var value: Double
    let setting: PointSetting
    /// The `Preferences.Defaults` value the one tick marks.
    let defaultValue: Double
    let title: Text
    let detail: Text

    /// The visible value and the accessibility value, one text for both.
    static func points(_ value: Double) -> String {
        String(localized: "\(String(Int(value))) pt", comment: "A length in points.")
    }

    var body: some View {
        LabeledContent {
            Text(Self.points(value))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        } label: {
            title
            detail
        }
        // the slider below says the same name and value to VoiceOver
        .accessibilityHidden(true)
        Slider(
            value: $value,
            // no `step:`, which draws a tick per point; the
            // preference rounds to the step itself
            in: setting.range
        ) {
            title
        } minimumValueLabel: {
            bound(setting.range.lowerBound, alignment: .leading)
        } maximumValueLabel: {
            bound(setting.range.upperBound, alignment: .trailing)
        } ticks: {
            // a hint, not a detent: the value stays continuous
            SliderTick(defaultValue)
        }
        .labelsHidden()
        .accessibilityValue(Self.points(value))
        .accessibilityHint(detail)
    }

    /// A bound label as wide as a three-digit one, so every slider's track
    /// starts and ends at the same edges whatever its bounds.
    private func bound(_ value: Double, alignment: Alignment) -> some View {
        ZStack(alignment: alignment) {
            Text(Self.points(888)).hidden()
            Text(Self.points(value))
        }
        .monospacedDigit()
    }
}

/// The size control each style shows in Settings › Appearance: Thumbnail
/// size for Window Previews (#140), Icon size for App Icons (#145), and none
/// for List, whose rows have a fixed size (#147). Only the chosen style's
/// control appears; the other stored value is kept for a switch back.
enum StyleSizeControl: Equatable {
    case thumbnailWidth
    case iconSize

    init?(mode: AppearanceMode) {
        switch mode {
        case .appIcons: self = .iconSize
        case .windowPreviews: self = .thumbnailWidth
        case .list: return nil
        }
    }

    var setting: PointSetting {
        self == .thumbnailWidth ? .thumbnailWidth : .iconSize
    }

    /// The value the slider's tick marks, from `Preferences.Defaults` (#181).
    var defaultValue: Double {
        self == .thumbnailWidth ? Preferences.Defaults.thumbnailWidth : Preferences.Defaults.iconSize
    }

    var title: String {
        switch self {
        case .thumbnailWidth: String(localized: "Thumbnail size")
        case .iconSize: String(localized: "Icon size")
        }
    }

    var detail: String {
        switch self {
        case .thumbnailWidth:
            String(localized: "The width of each window preview. The height keeps a 16:10 shape.")
        case .iconSize: String(localized: "Smaller icons fit more windows on screen. Titles keep their size.")
        }
    }

    @MainActor
    func binding(_ preferences: Preferences) -> Binding<Double> {
        switch self {
        case .thumbnailWidth: Bindable(preferences).thumbnailWidth
        case .iconSize: Bindable(preferences).iconSize
        }
    }
}
