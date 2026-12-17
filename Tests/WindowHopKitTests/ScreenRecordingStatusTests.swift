import Foundation
import Testing

@testable import WindowHopKit

struct ScreenRecordingStatusTests {
    @Test func authorizedDeniedRestrictedAndNotDeterminedStates() {
        #expect(
            ScreenRecordingStatus.classify(
                preflightGranted: true, hasRequested: false, isRestricted: false) == .authorized)
        #expect(
            ScreenRecordingStatus.classify(
                preflightGranted: false, hasRequested: true, isRestricted: false) == .denied)
        #expect(
            ScreenRecordingStatus.classify(
                preflightGranted: false, hasRequested: false, isRestricted: true) == .restricted)
        #expect(
            ScreenRecordingStatus.classify(
                preflightGranted: false, hasRequested: false, isRestricted: false) == .notDetermined)
    }

    @Test func permissionRevocationChangesAuthorizedToBlocked() {
        let before = ScreenRecordingStatus.classify(
            preflightGranted: true, hasRequested: true, isRestricted: false)
        let after = ScreenRecordingStatus.classify(
            preflightGranted: false, hasRequested: true, isRestricted: false)

        #expect(before.isAuthorized)
        #expect(after.requiresPermission)
        #expect(after == .denied)
    }
}
