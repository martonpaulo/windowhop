import ApplicationServices
import Foundation
import Testing

@testable import WindowHopCore
@testable import WindowHopKit

/// How the result of an AX window read becomes a `WindowEnumeration`.
struct WindowEnumerationTests {
    @Test func axReadOutcomesMapToDistinctEnumerations() {
        let window = AXUIElementCreateApplication(getpid())
        let windows = [window, window] as CFArray

        #expect(
            AXUIElement.windowEnumeration(result: .success, value: windows).listedWindows == [window],
            "a normal success lists the windows, deduplicated")
        #expect(
            AXUIElement.windowEnumeration(result: .noValue, value: nil) == .listed([]),
            "an app with no windows is an empty success")
        #expect(
            AXUIElement.windowEnumeration(result: .cannotComplete, value: nil) == .unavailable,
            "a timeout is not an empty inventory")
        #expect(AXUIElement.windowEnumeration(result: .failure, value: nil) == .unavailable)
        #expect(
            AXUIElement.windowEnumeration(result: .invalidUIElement, value: nil) == .applicationInvalid,
            "a dead app element is reported as such")
    }
}
