// A Mac app's screens as PNG files, drawn off screen: no visible window, no Dock icon, no permission.
//
// Copy this file unchanged into the target that draws the pictures, an app's debug harness or its test
// support; what stays in the app is the list of its screens and their sample data. It needs AppKit and
// SwiftUI only.
//
//   let settings = try OffscreenPictures.useOwnSettings()          // the first line, before NSApplication
//   let pictures = try OffscreenPictures(folder: folder, names: ["panel-light", "panel-dark"])
//   for look in OffscreenPictures.Look.allCases {
//       try await pictures.draw(PanelView(), named: "panel-\(look.rawValue)", look: look)
//   }
//   try pictures.finish()                                          // a name never drawn fails here
//
// Settings. `useOwnSettings()` gives the process a throwaway store as `UserDefaults.standard`, so the app's
// own code, `@AppStorage` and AppKit's window frames neither read nor write the person's settings, in a
// packaged app too, whose domain is the installed app's. It replaces the getter in this process only.
// `CFFIXED_USER_HOME` does not do it: cfprefsd still reads and writes the real domain. The global domain
// (language, accent color) stays readable.
// shortcut: code that keeps a `UserDefaults.standard` it read before the call, or that calls CFPreferences
// itself, still reaches the real domain; call it first, and look here again if an app ever needs CFPreferences.
//
// Materials that the window server composes (glass, behind-window blur) are not in an off-screen picture;
// a published screenshot is a real capture (bench-release's lib/capture.sh).

import AppKit
import SwiftUI

@MainActor
package final class OffscreenPictures {
    package enum Look: String, CaseIterable, Sendable {
        case light, dark

        package var appearance: NSAppearance? { NSAppearance(named: self == .light ? .aqua : .darkAqua) }
    }

    /// Why a picture was not made; the text names it.
    package struct Failure: Error, CustomStringConvertible, Equatable {
        package let description: String
    }

    /// Pixels for each point, whatever the Mac's displays are.
    package static let defaultScale: CGFloat = 2
    private static let colorSpace = NSColorSpaceName.deviceRGB
    private static let bitsPerSample = 8
    private static let samplesPerPixel = 4  // red, green, blue, alpha
    /// Beyond any arrangement of displays.
    private static let beyondDisplays = NSPoint(x: -32_000, y: -32_000)
    private static let settleTurns = 10
    private static let settleTurn = Duration.milliseconds(20)

    private static var ownSettings: (store: UserDefaults, folder: URL)?

    private let folder: URL
    private let names: [String]
    private let scale: CGFloat
    private var drawn: Set<String> = []

    /// `names` is every picture this run makes, without `.png`.
    package init(folder: URL, names: [String], scale: CGFloat = OffscreenPictures.defaultScale) throws {
        guard !names.isEmpty else { throw Failure(description: "the list of pictures is empty") }
        guard Set(names).count == names.count else {
            let twice = Dictionary(grouping: names, by: { $0 }).filter { $0.value.count > 1 }.keys.sorted()
            throw Failure(description: "listed twice: \(twice.joined(separator: ", "))")
        }
        guard scale > 0 else { throw Failure(description: "the scale must be above zero, not \(scale)") }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        (self.folder, self.names, self.scale) = (folder, names, scale)
    }

    /// Gives this process settings of its own, empty, and returns them. Call it before anything reads a setting.
    @discardableResult
    package static func useOwnSettings() throws -> UserDefaults {
        if let ownSettings { return ownSettings.store }
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "offscreen-pictures-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A suite named by a path is that file, so nothing is left in ~/Library/Preferences.
        guard let store = UserDefaults(suiteName: folder.appending(path: "settings").path),
            let getter = class_getClassMethod(UserDefaults.self, #selector(getter: UserDefaults.standard))
        else { throw Failure(description: "the process could not get settings of its own") }
        let own: @convention(block) (AnyObject) -> UserDefaults = { _ in store }
        method_setImplementation(getter, imp_implementationWithBlock(own))
        guard UserDefaults.standard === store else {
            throw Failure(description: "UserDefaults.standard still reaches the app's own settings")
        }
        ownSettings = (store, folder)
        return store
    }

    /// Draws a SwiftUI view at `size`, or at the size it asks for.
    package func draw(_ view: some View, named name: String, look: Look, size: CGSize? = nil) async throws {
        let host = NSHostingView(rootView: view.environment(\.colorScheme, look == .light ? .light : .dark))
        host.appearance = look.appearance
        let window = Self.window(around: host, size: size ?? host.fittingSize, look: look)
        defer { window.contentView = nil }
        await Self.settle(host)
        try draw(host, named: name, look: look)
    }

    /// Draws a view as it is laid out now. A view in a window keeps that window's appearance without `look`.
    package func draw(_ view: NSView, named name: String, look: Look? = nil) throws {
        guard names.contains(name) else { throw Failure(description: "\(name): not in the list of pictures") }
        guard !drawn.contains(name) else { throw Failure(description: "\(name): drawn twice") }
        view.layoutSubtreeIfNeeded()
        let picture = try bitmap(of: view, named: name, appearance: look?.appearance ?? view.effectiveAppearance)
        guard !Self.isOneColor(picture) else {
            throw Failure(description: "\(name): the picture is empty, every pixel has one color")
        }
        guard let data = picture.representation(using: .png, properties: [:]) else {
            throw Failure(description: "\(name): the picture could not be written as PNG")
        }
        try data.write(to: folder.appending(path: "\(name).png"), options: .atomic)
        drawn.insert(name)
    }

    /// Fails when a listed picture was never drawn, and removes the run's own settings.
    package func finish() throws {
        if let own = Self.ownSettings {
            own.store.removePersistentDomain(forName: own.folder.appending(path: "settings").path)
            try? FileManager.default.removeItem(at: own.folder)
        }
        let missing = names.filter { !drawn.contains($0) }
        guard missing.isEmpty else {
            throw Failure(description: "never drawn: \(missing.joined(separator: ", "))")
        }
    }

    /// A window that holds `view` and is never ordered in: AppKit lays it out, and nobody sees it.
    package static func window(
        around view: NSView, size: CGSize, look: Look, styleMask: NSWindow.StyleMask = [.borderless]
    ) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: beyondDisplays, size: size), styleMask: styleMask, backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.appearance = look.appearance
        window.contentView = view
        window.setContentSize(size)
        return window
    }

    /// Turns of the main actor, so SwiftUI lays the view out and runs what its appearance starts.
    package static func settle(_ view: NSView) async {
        for _ in 0..<settleTurns {
            view.layoutSubtreeIfNeeded()
            // timing-independent: turns for SwiftUI's layout; an unfinished picture fails as empty or in review.
            try? await Task.sleep(for: settleTurn)
        }
    }

    private func bitmap(of view: NSView, named name: String, appearance: NSAppearance) throws -> NSBitmapImageRep {
        let size = view.bounds.size
        guard size.width > 0, size.height > 0,
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int((size.width * scale).rounded()),
                pixelsHigh: Int((size.height * scale).rounded()), bitsPerSample: Self.bitsPerSample,
                samplesPerPixel: Self.samplesPerPixel, hasAlpha: true, isPlanar: false, colorSpaceName: Self.colorSpace,
                bytesPerRow: 0, bitsPerPixel: 0)
        else { throw Failure(description: "\(name): the view has no size (\(size.width) x \(size.height))") }
        // The size in points is what makes AppKit draw text, symbols and strokes at `scale`.
        bitmap.size = size
        appearance.performAsCurrentDrawingAppearance { view.cacheDisplay(in: view.bounds, to: bitmap) }
        return bitmap
    }

    /// Whether every pixel is the same, as in a view that drew nothing or only its background.
    private static func isOneColor(_ bitmap: NSBitmapImageRep) -> Bool {
        guard let bytes = bitmap.bitmapData else { return true }
        let (row, pixel) = (bitmap.bytesPerRow, bitmap.bitsPerPixel / bitsPerSample)
        let used = bitmap.pixelsWide * pixel
        // Each pixel equals the one before it along the first row, and each row equals the first.
        guard memcmp(bytes, bytes + pixel, used - pixel) == 0 else { return false }
        return (1..<bitmap.pixelsHigh).allSatisfy { memcmp(bytes, bytes + $0 * row, used) == 0 }
    }
}
