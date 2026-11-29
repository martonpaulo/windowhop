import SwiftUI
import WindowHopKit

/// One bounded length in points: its name, description and value, then a
/// slider between the bounds. VoiceOver hears the slider alone, with the same
/// name, value and description.
struct PointSlider: View {
    @Binding var value: Double
    let setting: PointSetting
    let title: Text
    let detail: Text

    private static func points(_ value: Double) -> String {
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
