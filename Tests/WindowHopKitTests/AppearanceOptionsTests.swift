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
}
