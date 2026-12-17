import AppKit
import WindowHopKit

/// The snapshots the tiles draw; the capture module's `PreviewProvider` in the app.
@MainActor
public protocol PreviewCache: AnyObject {
    func cachedPreview(for id: AnyHashable, spec: TileCaptureSpec) -> NSImage?
}

/// What Settings › About reads and asks of the software updater; `UpdateManager`
/// in the app. Its implementation is `@Observable`, so the pane follows it.
@MainActor
public protocol Updater: AnyObject {
    var isAvailable: Bool { get }
    var availableVersion: String? { get }
    var lastCheckDate: Date? { get }
    var automaticallyChecksForUpdates: Bool { get set }
    func checkForUpdates()
}
