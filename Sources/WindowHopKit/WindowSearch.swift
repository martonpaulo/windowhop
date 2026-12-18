import Foundation

/// Finding a window by typing while the switcher is open (#208): the text typed so
/// far, which windows it keeps, and which of them is the best match. Values only; the
/// session feeds it keys and the panels show what it returns.
public struct WindowSearch: Equatable, Sendable {
    /// One window as the search sees it: its identity and the two names it matches by.
    public struct Candidate<ID: Hashable> {
        public let id: ID
        public let title: String
        public let appName: String

        public init(id: ID, title: String, appName: String) {
            self.id = id
            self.title = title
            self.appName = appName
        }
    }

    /// What the typed text keeps, in the order the candidates came in.
    public struct Result<ID: Hashable> {
        public let matches: [ID]
        /// The match to select: the earliest and best-placed one; nil with no match.
        public let best: ID?
    }

    /// The text as typed; the rules fold it, the panel shows it as it is.
    public private(set) var text = ""

    public init() {}

    /// True with nothing typed: the switcher then works as it does without search.
    public var isEmpty: Bool { terms.isEmpty }

    /// Adds typed characters. Control characters and a lone space at the start are
    /// not text, so a stray key never opens a filter.
    public mutating func type(_ characters: String) {
        for character in characters where !character.isNewline && !isControl(character) {
            if character == " " && text.isEmpty { continue }
            text.append(character)
        }
    }

    /// Delete: removes the last letter. Returns false when there was none.
    @discardableResult
    public mutating func deleteLast() -> Bool {
        guard !text.isEmpty else { return false }
        text.removeLast()
        return true
    }

    /// Escape: clears the filter. Returns true when there was one to clear, so the
    /// caller closes the switcher only when it returns false.
    @discardableResult
    public mutating func clear() -> Bool {
        guard !text.isEmpty else { return false }
        text = ""
        return true
    }

    /// Case and accents do not count: "cafe" finds "Café".
    static func fold(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// The words of the typed text; a window must hold every one, in its title or its app name.
    private var terms: [String] {
        Self.fold(text).split(whereSeparator: { $0 == " " }).map(String.init)
    }

    /// Windows that hold every word, by title or app name. With nothing typed, every
    /// window stays and the first one is best, so an empty search changes nothing.
    public func filter<ID: Hashable>(_ candidates: [Candidate<ID>]) -> Result<ID> {
        let words = terms
        guard !words.isEmpty else {
            return Result(matches: candidates.map(\.id), best: candidates.first?.id)
        }
        var ranked: [(id: ID, rank: Int)] = []
        for candidate in candidates {
            let title = Self.fold(candidate.title)
            let app = Self.fold(candidate.appName)
            var rank = 0
            var matched = true
            for word in words {
                guard let placed = Self.placement(of: word, in: title, app) else {
                    matched = false
                    break
                }
                rank += placed
            }
            if matched { ranked.append((candidate.id, rank)) }
        }
        // the lowest rank wins; `min` keeps the earliest of equals, which is the most recent window
        let best = ranked.indices.min { ranked[$0].rank < ranked[$1].rank }.map { ranked[$0].id }
        return Result(matches: ranked.map(\.id), best: best)
    }

    /// How well a word fits: 0 starts a title, 1 starts the app name or a word of the
    /// title, 2 is inside either; nil when it is in neither.
    private static func placement(of word: String, in title: String, _ app: String) -> Int? {
        if title.hasPrefix(word) { return 0 }
        if app.hasPrefix(word) || title.contains(" " + word) { return 1 }
        if title.contains(word) || app.contains(word) { return 2 }
        return nil
    }

    private func isControl(_ character: Character) -> Bool {
        character.unicodeScalars.contains { $0.properties.generalCategory == .control }
    }
}
