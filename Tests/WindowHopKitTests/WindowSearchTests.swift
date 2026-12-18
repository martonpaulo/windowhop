import Testing

@testable import WindowHopKit

@Suite struct WindowSearchTests {
    private typealias Candidate = WindowSearch.Candidate<Int>

    private let windows = [
        Candidate(id: 1, title: "Inbox — Mail", appName: "Mail"),
        Candidate(id: 2, title: "Café menu", appName: "Pages"),
        Candidate(id: 3, title: "notes.txt", appName: "TextEdit"),
        Candidate(id: 4, title: "Draft", appName: "Mail"),
    ]

    private func search(_ text: String) -> WindowSearch {
        var search = WindowSearch()
        search.type(text)
        return search
    }

    @Test func emptySearchKeepsEveryWindowAndTheFirstIsBest() {
        let result = WindowSearch().filter(windows)
        #expect(result.matches == [1, 2, 3, 4])
        #expect(result.best == 1)
        #expect(WindowSearch().isEmpty)
    }

    @Test func matchesTitleOrAppNameIgnoringCaseAndAccents() {
        #expect(search("CAFE").filter(windows).matches == [2])
        #expect(search("textedit").filter(windows).matches == [3])
        #expect(search("mail").filter(windows).matches == [1, 4])
    }

    @Test func everyWordMustMatch() {
        #expect(search("mail draft").filter(windows).matches == [4])
        #expect(search("mail zzz").filter(windows).matches.isEmpty)
    }

    @Test func aTitleStartBeatsAnAppNameBeatsAnInnerMatch() {
        let candidates = [
            Candidate(id: 1, title: "Reading list", appName: "Notes"),
            Candidate(id: 2, title: "Plan", appName: "Notes"),
            Candidate(id: 3, title: "Notes on plan", appName: "Pages"),
        ]
        #expect(search("notes").filter(candidates).best == 3)
        #expect(search("not").filter(candidates).matches == [1, 2, 3])
        #expect(search("ing").filter(candidates).best == 1)
    }

    @Test func equalRanksKeepTheMostRecentWindow() {
        #expect(search("mail").filter(windows).best == 1)
    }

    @Test func noMatchHasNoBest() {
        let result = search("zzz").filter(windows)
        #expect(result.matches.isEmpty)
        #expect(result.best == nil)
    }

    @Test func deleteRemovesTheLastLetterAndEscapeClearsFirst() {
        var typed = search("ab")
        let deleted = typed.deleteLast()
        #expect(deleted)
        #expect(typed.text == "a")
        let cleared = typed.clear()
        #expect(cleared)
        #expect(typed.isEmpty)
        let clearedAgain = typed.clear()
        #expect(!clearedAgain, "a second Escape finds nothing to clear, so it closes the switcher")
        let deletedAgain = typed.deleteLast()
        #expect(!deletedAgain)
    }

    @Test func strayKeysAreNotText() {
        var typed = WindowSearch()
        typed.type(" ")
        typed.type("\u{1B}\r\t")
        #expect(typed.isEmpty)
        #expect(typed.text.isEmpty)
        typed.type("a b")
        #expect(typed.text == "a b")
    }
}
