import AppKit
import WindowHopKit
import WindowHopSupport

/// Posts the switcher's selection announcement — the only accessible output of
/// a selection change, because nothing moves VoiceOver focus into the panel.
///
/// Selection is one shared state across mirrored panels, so it has one poster:
/// `SwitcherPanelGroup` owns a single announcer and one semantic change speaks
/// once, whatever the number of target displays.
@MainActor
final class SelectionAnnouncer {
    /// Receives the announced window's identity, nil when a search found none, and
    /// the text to speak.
    typealias Post = @MainActor (_ id: AnyHashable?, _ text: String) -> Void

    private let preferences: Preferences
    private let post: Post

    /// The window identity spoken last, or nil when no session is presented.
    private(set) var lastAnnouncedID: AnyHashable?

    init(
        preferences: Preferences,
        post: @escaping Post = SelectionAnnouncer.postToApplication
    ) {
        self.preferences = preferences
        self.post = post
    }

    /// Announces `item` unconditionally: an explicit selection re-confirms its
    /// target even when it did not move (a one-item wrap).
    func announce(_ item: SwitcherItem) {
        lastAnnouncedID = item.id
        let text = SwitcherTileView.accessibilityText(for: item, showTabCounts: preferences.showTabCounts)
        post(item.id, SwitcherTileView.shortcutHint(for: item).map { "\(text). \($0)" } ?? text)
    }

    /// Announces `item` only when it is a different window from the last one
    /// spoken: a live refresh that replaced the selected window must say so,
    /// while a title, preview or appended-window refresh must stay silent.
    func announceIfChanged(_ item: SwitcherItem) {
        guard item.id != lastAnnouncedID else { return }
        announce(item)
    }

    /// Announces a changed search (#208): the typed text, how many windows it found, and
    /// the selected one, without its letter, because this is spoken again at each key.
    /// `search` is nil when the text is gone.
    func announce(_ search: ShownSearch?, found: Int, selected: SwitcherItem?) {
        lastAnnouncedID = selected?.id
        let window = selected.map {
            SwitcherTileView.accessibilityText(for: $0, showTabCounts: preferences.showTabCounts)
        }
        let result =
            search.map { SwitcherSearchView.spokenText($0, found: found) }
            ?? String(localized: "Search cleared", comment: "Spoken when the typed text is gone.")
        post(selected?.id, window.map { "\(result). \($0)" } ?? result)
    }

    /// Forgets the last target, at the end of a presentation.
    func reset() {
        lastAnnouncedID = nil
    }

    private static func postToApplication(_: AnyHashable?, text: String) {
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [
                .announcement: text,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
    }
}
