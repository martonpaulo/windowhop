import Foundation

/// The bounds of one user-chosen dimension in points: a closed range and a step.
/// Settings › Appearance offers only bounded options (#142); each has its
/// default in `Preferences.Defaults` and its bounds here, so the slider, the
/// stored value and the panel all agree on one rule.
public struct PointSetting: Sendable, Equatable {
    public let range: ClosedRange<Double>
    public let step: Double

    public init(range: ClosedRange<Double>, step: Double) {
        self.range = range
        self.step = step
    }

    /// The nearest in-range multiple of `step`, counted from the lower bound.
    /// A non-finite value (a damaged store) takes `fallback`, the default.
    public func clamped(_ value: Double, fallback: Double) -> Double {
        guard value.isFinite else { return fallback }
        let bounded = min(max(value, range.lowerBound), range.upperBound)
        let steps = ((bounded - range.lowerBound) / step).rounded()
        return min(range.lowerBound + steps * step, range.upperBound)
    }

    /// A stored property-list value read as a length: a finite number, never a
    /// Boolean, which `as? Double` would read as 0 or 1.
    public static func storedLength(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber,
            CFGetTypeID(number) != CFBooleanGetTypeID(),
            number.doubleValue.isFinite
        else { return nil }
        return number.doubleValue
    }

    /// The panel's outer inset around the tile grid, equal on all four sides.
    public static let panelPadding = PointSetting(range: 8...40, step: 1)

    /// The Window Previews canvas width; its height follows the fixed 16:10
    /// shape (#140).
    public static let thumbnailWidth = PointSetting(range: 128...360, step: 1)
}
