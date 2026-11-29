import Foundation
import Testing

@testable import WindowHopKit

/// The bounds of the user-chosen appearance dimensions (#142).
struct AppearanceOptionsTests {
    private let padding = PointSetting.panelPadding

    @Test func panelPaddingRunsFromEightToFortyInOnePointSteps() {
        #expect(padding.range == 8...40)
        #expect(padding.step == 1)
    }

    @Test func valuesBelowAndAboveTheRangeClampToItsBounds() {
        #expect(padding.clamped(3, fallback: 16) == 8)
        #expect(padding.clamped(-20, fallback: 16) == 8)
        #expect(padding.clamped(41, fallback: 16) == 40)
    }

    @Test func aValueBetweenStepsRoundsToTheNearestStep() {
        #expect(padding.clamped(12.4, fallback: 16) == 12)
        #expect(padding.clamped(12.6, fallback: 16) == 13)
        #expect(padding.clamped(39.9, fallback: 16) == 40)
    }

    @Test func aNonFiniteValueTakesTheFallback() {
        #expect(padding.clamped(.nan, fallback: 16) == 16)
        #expect(padding.clamped(.infinity, fallback: 16) == 16)
    }

    @MainActor
    @Test func theDefaultLiesInsideTheRange() {
        #expect(padding.range.contains(Preferences.Defaults.panelPadding))
        #expect(padding.clamped(Preferences.Defaults.panelPadding, fallback: 0) == Preferences.Defaults.panelPadding)
    }

    @Test func thumbnailWidthRunsFrom128To360InOnePointSteps() {
        let width = PointSetting.thumbnailWidth
        #expect(width.range == 128...360)
        #expect(width.clamped(100, fallback: 188) == 128)
        #expect(width.clamped(500, fallback: 188) == 360)
        #expect(width.clamped(.nan, fallback: 188) == 188)
        #expect(width.range.contains(Preferences.Defaults.thumbnailWidth))
    }

    /// A Boolean is never a length, though `as? Double` reads it as 0 or 1.
    @Test func aStoredLengthIsAFiniteNumberAndNeverABoolean() {
        #expect(PointSetting.storedLength(NSNumber(value: 24.0)) == 24)
        #expect(PointSetting.storedLength(NSNumber(value: 3)) == 3)
        #expect(PointSetting.storedLength(NSNumber(value: true)) == nil)
        #expect(PointSetting.storedLength(kCFBooleanFalse) == nil)
        #expect(PointSetting.storedLength("24") == nil)
        #expect(PointSetting.storedLength(Double.infinity) == nil)
        #expect(PointSetting.storedLength(nil) == nil)
    }
}
