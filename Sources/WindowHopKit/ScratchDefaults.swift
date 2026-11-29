import Foundation

/// Names for throwaway `UserDefaults` suites outside the test target, such as the
/// debug harness's settings (#184). Tests use `TestDefaults` instead.
///
/// A suite named without a path lands in `~/Library/Preferences`, and nothing can
/// remove it there: `removePersistentDomain(forName:)` only empties the domain,
/// and cfprefsd writes the empty domain back to `<name>.plist` after the process
/// exits (#129). An absolute path makes cfprefsd write `<path>.plist` instead,
/// under `$TMPDIR`, which macOS purges.
public enum ScratchDefaults {
    public static let directory = FileManager.default.temporaryDirectory
        .appending(path: "windowhop-scratch-defaults", directoryHint: .isDirectory)

    /// The absolute suite name for `name`, its folder created first.
    public static func suiteName(_ name: String) -> String {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: name).path(percentEncoded: false)
    }
}
