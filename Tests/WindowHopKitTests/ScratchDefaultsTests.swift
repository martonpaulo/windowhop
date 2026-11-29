import Foundation
import Testing

@testable import WindowHopKit

/// A scratch suite is an absolute path under $TMPDIR, so cfprefsd writes its plist
/// there and never into ~/Library/Preferences (#184, the mechanism proven in #129).
struct ScratchDefaultsTests {
    @Test func theSuiteNameIsAnAbsolutePathUnderTheTemporaryDirectory() {
        let name = ScratchDefaults.suiteName("WindowHop.DebugHarness.switcher-icons-48-dark")

        #expect(name.hasPrefix("/"))
        #expect(name.hasPrefix(FileManager.default.temporaryDirectory.path(percentEncoded: false)))
        #expect(name.hasSuffix("/WindowHop.DebugHarness.switcher-icons-48-dark"))
    }
}
