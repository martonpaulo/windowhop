import AppKit
import Testing
import WindowHopKit
import WindowHopTestSupport

@testable import WindowHopAccessibility

extension SharedAppState {
    /// An app that rebuilds a window keeps its turn in the list (AltTab eb4c08ca).
    /// The elements are stand-ins that no app answers for; Finder only lends its
    /// process, and nothing is sent to it but a read.
    @MainActor
    struct WindowReplacementTests {
        @Test func aRebuiltWindowIsAskedForAndTakesTheOldPlace() throws {
            guard
                let finder = NSRunningApplication.runningApplications(
                    withBundleIdentifier: "com.apple.finder"
                ).first
            else { try Test.cancel("needs a logged-in session with Finder running") }
            let isolated = try IsolatedPreferences()
            let store = WindowStore(preferences: isolated.preferences, evictPreview: { _ in })
            defer {
                store.stop()
                isolated.remove()
            }
            var asked: [pid_t] = []
            store.rediscover = { asked.append($0.pid) }
            store.start()

            func open(_ element: AXUIElement, x: CGFloat) {
                var attributes = AXAttributes()
                attributes.title = "Window \(Int(x))"
                attributes.role = "AXWindow"
                attributes.subrole = "AXStandardWindow"
                attributes.position = CGPoint(x: x, y: 0)
                attributes.size = CGSize(width: 800, height: 600)
                store.windowEvent(
                    kAXWindowCreatedNotification, element: element, pid: finder.processIdentifier,
                    attributes: attributes, tabs: .standalone)
            }
            // an element is told apart by its process number, and these have no process
            let elements = (0..<4).map { AXUIElementCreateApplication(900_000 + $0) }
            for index in 0..<3 { open(elements[index], x: CGFloat(index * 100)) }

            store.windowDestroyed(elements[0])
            #expect(asked == [finder.processIdentifier])
            open(elements[3], x: 0)

            // a slide show is main only while its app is in front, and stays a window
            let slideShow = AXUIElementCreateApplication(900_010)
            for isMain in [true, false] {
                var attributes = AXAttributes()
                attributes.role = "AXWindow"
                attributes.subrole = "AXUnknown"
                attributes.isMain = isMain
                attributes.size = CGSize(width: 1920, height: 1080)
                store.windowEvent(
                    kAXWindowCreatedNotification, element: slideShow, pid: finder.processIdentifier,
                    attributes: attributes, tabs: .standalone)
                #expect(store.windows.first { $0.ax == slideShow }?.isActual == true)
            }

            let mine = store.windows.compactMap(\.ax).filter(elements.contains)
            #expect(mine == [elements[3], elements[1], elements[2]])
        }
    }
}
