import AppKit
import ApplicationServices
import SwiftUI
import Testing
import WindowHopKit
import WindowHopTestSupport

@testable import WindowHopUI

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
        struct Element: Equatable {
            let role: String?
            let label: String?
            let selected: Bool
            var value: String? = nil
        }

        /// Finishes launching, then asks the app one question as an assistive
        /// client would, from another thread while the main run loop serves it.
        static func enableAccessibilityTree() {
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
            elements(of: AppearanceModePicker(selection: .constant(mode)))
        }

        /// Every element of `view` hosted off screen, depth first.
        static func elements(
            of view: some View, size: NSSize = NSSize(width: 520, height: 160)
        ) -> [Element] {
            enableAccessibilityTree()
            let hosting = NSHostingView(rootView: view)
            hosting.frame = NSRect(origin: .zero, size: size)
            hosting.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            var found: [Element] = []
            // a node of a full pane can answer with an attributed string, which a
            // typed `String?` call cannot bridge; read the object and convert it
            func text(_ node: AnyObject, _ selector: Selector) -> String? {
                guard let object = node as? NSObject, object.responds(to: selector) else { return nil }
                switch object.perform(selector)?.takeUnretainedValue() {
                case let string as String: return string
                case let attributed as NSAttributedString: return attributed.string
                case let number as NSNumber: return number.stringValue
                default: return nil
                }
            }
            func walk(_ node: AnyObject) {
                found.append(
                    Element(
                        role: (node.accessibilityRole?() ?? nil)?.rawValue,
                        label: text(node, #selector(NSAccessibilityProtocol.accessibilityLabel)),
                        selected: node.isAccessibilitySelected?() ?? false,
                        value: text(node, #selector(NSAccessibilityProtocol.accessibilityValue))))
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

    /// What VoiceOver hears from the Preview scaling control (#146): a control
    /// labelled "Preview scaling" whose value names the chosen option, shown
    /// only in Window Previews.
    @Suite(.enabled("needs Accessibility trust to ask the app") { AXIsProcessTrusted() })
    @MainActor
    struct PreviewScalingAccessibilityTests {
        private func pane(_ mode: AppearanceMode, _ scaling: PreviewScaling) throws
            -> (elements: [AppearanceModePickerAccessibilityTests.Element], isolated: IsolatedPreferences)
        {
            let isolated = try IsolatedPreferences()
            isolated.preferences.appearanceMode = mode
            isolated.preferences.previewScaling = scaling
            let elements = AppearanceModePickerAccessibilityTests.elements(
                of: AppearancePane(
                    preferences: isolated.preferences, screenRecording: SystemAccess.fixed().screenRecording,
                    evictPreviews: {}),
                size: NSSize(width: 620, height: 900))
            return (elements, isolated)
        }

        @Test(arguments: PreviewScaling.allCases)
        func windowPreviewsLabelsTheControlWithItsValue(_ scaling: PreviewScaling) throws {
            let (elements, isolated) = try pane(.windowPreviews, scaling)
            defer { isolated.remove() }
            let control = elements.first { $0.label == "Preview scaling" }
            #expect(control != nil, "\(elements.compactMap(\.label))")
            #expect(control?.role == NSAccessibility.Role.radioGroup.rawValue)
            // the sibling pickers keep their names, segmented and menu alike
            #expect(
                elements.contains {
                    $0.label == "Enlarge preview after a pause"
                        && $0.role == NSAccessibility.Role.popUpButton.rawValue
                })
            #expect(
                elements.contains {
                    $0.label == "Shorten long titles" && $0.role == NSAccessibility.Role.radioGroup.rawValue
                })
            // a radio button's value is 1 when it is the chosen option
            let names = PreviewScaling.allCases.map(\.displayName)
            let options = elements.filter {
                $0.role == NSAccessibility.Role.radioButton.rawValue && names.contains($0.label ?? "")
            }
            #expect(options.map(\.label) == names)
            #expect(options.map { $0.value == "1" } == PreviewScaling.allCases.map { $0 == scaling })
        }

        @Test func appIconsHasNoScalingControl() throws {
            let (elements, isolated) = try pane(.appIcons, .fit)
            defer { isolated.remove() }
            #expect(!elements.contains { $0.label == "Preview scaling" })
        }
    }
}
