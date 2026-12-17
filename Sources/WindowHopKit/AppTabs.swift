import Foundation

/// The rules of the tabs list (#192): where an application keeps its tabs,
/// which accessibility elements are tabs, and what the list shows. The normal
/// switcher never uses them: there, tabs are never entries.
public enum TabSource: Equatable, Sendable {
    /// The macOS tab bar (Finder, Terminal, …): an `AXTabGroup` that is a direct
    /// child of the window.
    case nativeTabBar
    /// A browser's own tab strip, several levels inside the window.
    case browserTabStrip

    /// The browsers whose tab strip is searched for, by bundle identifier. Any
    /// other app is read only for a native tab bar, so a tab view inside a
    /// document or an inspector is never taken for tabs. Channels (`.beta`,
    /// `.nightly`, `.canary`, …) share their browser's prefix. Vivaldi is left out:
    /// it draws its tabs in a web page, which is never searched.
    static let browserIdentifiers = [
        "com.brave.Browser", "com.google.Chrome", "org.chromium.Chromium", "com.microsoft.edgemac",
        "com.operasoftware.Opera",
        "com.apple.Safari", "com.apple.SafariTechnologyPreview",
    ]

    public init(bundleIdentifier: String?) {
        let isBrowser = Self.browserIdentifiers.contains { browser in
            bundleIdentifier == browser || bundleIdentifier?.hasPrefix(browser + ".") == true
        }
        self = isBrowser ? .browserTabStrip : .nativeTabBar
    }
}

/// Finds the tab buttons of one window. Generic over the element, so the rule
/// is tested without Accessibility.
public enum TabStripSearch {
    /// One element's role, subrole and children, as read in one call.
    public struct Node<Element> {
        public let role: String?
        public let subrole: String?
        public let children: [Element]

        public init(role: String?, subrole: String?, children: [Element]) {
            self.role = role
            self.subrole = subrole
            self.children = children
        }
    }

    /// Measured on macOS 27: Brave's tabs are 8 levels deep and its whole
    /// window, page excluded, is about 60 elements plus one per tab. The bounds
    /// only stop a window that is nothing like a browser's.
    static let maximumDepth = 16
    static let maximumReads = 2000

    /// The tab buttons of the first tab strip under `window`, in order; empty
    /// when it has none. `read` throws when the app does not answer, which ends
    /// the search: a partial strip is never returned.
    public static func tabButtons<Element>(
        in window: Element, source: TabSource, read: (Element) throws -> Node<Element>
    ) rethrows -> [Element] {
        var reads = 0
        func node(_ element: Element) throws -> Node<Element>? {
            guard reads < maximumReads else { return nil }
            reads += 1
            return try read(element)
        }
        /// Every tab button below a tab strip: Chromium and AppKit put them
        /// right inside it, Safari may wrap them.
        func buttons(in elements: [Element], depth: Int) throws -> [Element] {
            guard depth < maximumDepth else { return [] }
            var found: [Element] = []
            for element in elements {
                guard let child = try node(element) else { break }
                if child.subrole == "AXTabButton" || (source == .browserTabStrip && child.role == "AXRadioButton") {
                    found.append(element)
                } else if source == .browserTabStrip {
                    found += try buttons(in: child.children, depth: depth + 1)
                }
            }
            return found
        }
        func firstStrip(in elements: [Element], depth: Int) throws -> [Element] {
            guard depth < maximumDepth else { return [] }
            for element in elements {
                guard let child = try node(element) else { break }
                // a page is never searched: its own tab controls are not tabs,
                // and reading it would be slow and private
                if child.role == "AXWebArea" { continue }
                let found: [Element]
                if child.role == "AXTabGroup" {
                    found = try buttons(in: child.children, depth: depth + 1)
                } else if source == .browserTabStrip {
                    found = try firstStrip(in: child.children, depth: depth + 1)
                } else {
                    continue
                }
                if !found.isEmpty { return found }
            }
            return []
        }
        guard let root = try node(window) else { return [] }
        return try firstStrip(in: root.children, depth: 1)
    }
}

/// What the tabs list shows: each window's tabs in order, or the window itself
/// when it has no readable tab.
public enum AppTabList {
    public struct Entry: Equatable, Sendable {
        public let window: Int
        /// The tab's position in its window; nil for a window entry.
        public let tab: Int?

        public init(window: Int, tab: Int?) {
            self.window = window
            self.tab = tab
        }
    }

    /// `selectedTabs` holds, for each window in list order, one value per tab:
    /// whether it is its window's current tab. The list starts on the current
    /// tab of the first window, the one in front, so confirming at once changes
    /// nothing.
    public static func make(selectedTabs: [[Bool]]) -> (entries: [Entry], initialIndex: Int) {
        let entries = selectedTabs.enumerated().flatMap { window, tabs in
            tabs.isEmpty
                ? [Entry(window: window, tab: nil)]
                : tabs.indices.map { Entry(window: window, tab: $0) }
        }
        return (entries, selectedTabs.first?.firstIndex(of: true) ?? 0)
    }

    /// Chromium adds the tab's memory use to its accessibility title ("Inbox -
    /// Memory usage - 14.4 MB"), in the browser's language. The size at the end
    /// is what identifies the note.
    public static func title(fromAccessibilityTitle title: String) -> String {
        title.replacing(/\s-\s[^-]+\s-\s\d+(?:[.,]\d+)*\s(?:KB|MB|GB)$/, with: "")
    }
}
