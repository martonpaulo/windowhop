import AppKit
import ApplicationServices
import SwiftUI
import Testing

@testable import WindowHopCore
@testable import WindowHopKit

extension SharedAppState {
    /// What VoiceOver hears from the Settings › Appearance style picker (#182):
    /// the three styles as buttons, in order, and the selected trait on the
    /// chosen one only.
    ///
    /// SwiftUI builds a hosting view's accessibility nodes only once the app
    /// has finished launching and an assistive client has asked it something,
    /// so the test does both; the picker is never put in a window. Asking
    /// needs the test process trusted for Accessibility, true for `make check`
    /// on a Mac and false on a hosted runner, where the suite is skipped.
    @Suite(.enabled("needs Accessibility trust to ask the app") { AXIsProcessTrusted() })
    @MainActor
    struct AppearanceModePickerAccessibilityTests {
        /// One element as VoiceOver reads it.
        private struct Element: Equatable {
            let role: String?
            let label: String?
            let selected: Bool
        }

        /// Finishes launching, then asks the app one question as an assistive
        /// client would, from another thread while the main run loop serves it.
        private static func enableAccessibilityTree() {
            let app = NSApplication.shared
            if app.activationPolicy() != .prohibited { app.setActivationPolicy(.prohibited) }
            app.finishLaunching()
            let asked = DispatchSemaphore(value: 0)
            let pid = getpid()
            DispatchQueue.global().async {
                var role: CFTypeRef?
                _ = AXUIElementCopyAttributeValue(
                    AXUIElementCreateApplication(pid), kAXRoleAttribute as CFString, &role)
                asked.signal()
            }
            let deadline = Date().addingTimeInterval(5)
            while asked.wait(timeout: .now()) == .timedOut, Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            }
        }

        /// The picker's elements, depth first, for one chosen style. SwiftUI's
        /// nodes answer the accessibility methods without conforming to
        /// `NSAccessibilityProtocol` in Swift, so they are asked dynamically.
        private static func elements(selecting mode: AppearanceMode) -> [Element] {
            enableAccessibilityTree()
            let hosting = NSHostingView(rootView: AppearanceModePicker(selection: .constant(mode)))
            hosting.frame = NSRect(x: 0, y: 0, width: 520, height: 160)
            hosting.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            var found: [Element] = []
            func walk(_ node: AnyObject) {
                found.append(
                    Element(
                        role: (node.accessibilityRole?() ?? nil)?.rawValue,
                        label: node.accessibilityLabel?() ?? nil,
                        selected: node.isAccessibilitySelected?() ?? false))
                for child in (node.accessibilityChildren?() ?? nil) ?? [] {
                    walk(child as AnyObject)
                }
            }
            walk(hosting)
            return found
        }

        private static func buttons(selecting mode: AppearanceMode) -> [Element] {
            elements(selecting: mode).filter { $0.role == NSAccessibility.Role.button.rawValue }
        }

        @Test func exposesTheThreeStylesAsButtonsInOrder() {
            let labels = Self.buttons(selecting: .appIcons).map(\.label)
            #expect(labels == AppearanceMode.allCases.map(\.displayName))
            #expect(labels == ["App Icons", "Window Previews", "List"])
            let group = Self.elements(selecting: .appIcons).first { $0.label == "Switcher style" }
            #expect(group?.role == NSAccessibility.Role.group.rawValue)
        }

        @Test(arguments: AppearanceMode.allCases)
        func onlyTheChosenStyleIsSelected(_ mode: AppearanceMode) {
            let selected = Self.buttons(selecting: mode).map(\.selected)
            #expect(selected == AppearanceMode.allCases.map { $0 == mode })
        }
    }
}
