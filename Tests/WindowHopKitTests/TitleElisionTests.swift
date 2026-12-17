import Foundation
import Testing

@testable import WindowHopKit

/// The rule that shortens a long title in the middle or at the start (#144),
/// with a character budget standing in for the tile's measured title zone.
struct TitleElisionTests {
    private func budget(_ count: Int) -> (String) -> Bool { { $0.count <= count } }

    private let long = "windowhop — Project — Visual Studio Code"

    @Test func aTitleThatFitsIsUnchangedInEveryMode() {
        for mode in TitleTruncation.allCases {
            #expect(TitleElision.fit("Inbox", truncation: mode, fits: budget(20)) == "Inbox")
        }
    }

    @Test func endNeverShortensTheString() {
        // End stays on AppKit's own tail truncation, today's rendering
        #expect(TitleElision.fit(long, truncation: .end, fits: budget(5)) == long)
    }

    @Test func middleKeepsBothEndsAroundOneEllipsis() {
        let result = TitleElision.fit(long, truncation: .middle, fits: budget(21))
        #expect(result.count <= 21)
        #expect(result.hasPrefix("windowhop"))
        #expect(result.hasSuffix("Code"))
        #expect(result.components(separatedBy: TitleElision.ellipsis).count == 2)
    }

    @Test func startKeepsTheTailAfterOneLeadingEllipsis() {
        let result = TitleElision.fit("Inbox — Work — Google Chrome", truncation: .start, fits: budget(16))
        #expect(result.hasPrefix("…") && result.hasSuffix("Google Chrome"))
        #expect(result.count <= 16)
    }

    @Test func theResultAlwaysFits() {
        for mode in [TitleTruncation.middle, .start] {
            for count in 1...long.count {
                #expect(TitleElision.fit(long, truncation: mode, fits: budget(count)).count <= count)
            }
        }
    }

    @Test func anEmojiOrACombiningAccentAtTheCutIsNeverSplit() {
        let title = "Café\u{301} 👩‍👩‍👧 notes — Work"
        for mode in [TitleTruncation.middle, .start] {
            for count in 1..<title.count {
                let result = TitleElision.fit(title, truncation: mode, fits: budget(count))
                // every kept character is one of the title's whole characters
                #expect(result.allSatisfy { $0 == "…" || title.contains($0) })
            }
        }
    }

    @Test func noSpaceSitsNextToTheEllipsis() {
        for mode in [TitleTruncation.middle, .start] {
            for count in 1..<long.count {
                let result = TitleElision.fit(long, truncation: mode, fits: budget(count))
                #expect(!result.contains(" …") && !result.contains("… "))
            }
        }
    }

    @Test func theEmptyStringAndAOneCharacterBudgetGiveTheEllipsis() {
        #expect(TitleElision.fit("", truncation: .middle, fits: { _ in false }) == "…")
        #expect(TitleElision.fit(long, truncation: .start, fits: budget(1)) == "…")
    }

    @Test func aLongCollisionTitleKeepsItsFolderQualifier() {
        let title = "~/proj/api/services/billing/handlers — zsh — 120×40 — Work"
        for mode in [TitleTruncation.middle, .start] {
            #expect(TitleElision.fit(title, truncation: mode, fits: budget(24)).hasSuffix(" — Work"))
        }
    }

    @Test func middleWithALineRuleFillsTheFirstLineThenKeepsTheTail() {
        // a line holds 12 characters, the zone two lines
        let result = TitleElision.fit(
            long, truncation: .middle, fits: budget(24), fitsFirstLine: budget(12))

        #expect(result == "windowhop —…Studio Code")
        #expect(result.count <= 24)
    }

    // MARK: Words wider than a line (#180)

    /// A line holds `count` characters; a break is allowed after each `/`.
    private func cutWords(_ title: String, line count: Int) -> String {
        TitleElision.cuttingOverlongWords(
            title, fitsLine: budget(count),
            lastBreak: { word, within in
                let slashes = Array(word.prefix(within)).indices.filter { Array(word)[$0] == "/" }
                return slashes.last.map { $0 + 1 }
            })
    }

    @Test func aWordWiderThanALineIsCutWithAnEllipsisInsteadOfSplit() {
        #expect(cutWords("Downloads", line: 7) == "Downlo…")
        #expect(cutWords("Notes.txt — Work", line: 8) == "Notes.t… — Work")
    }

    @Test func wordsThatFitAndTheirSpacingAreUnchanged() {
        #expect(cutWords("Inbox — Work", line: 8) == "Inbox — Work")
        #expect(cutWords(" two  spaces ", line: 8) == " two  spaces ")
    }

    @Test func aWordKeepsTheBreaksTheTextSystemAllowsInsideIt() {
        // wraps after each `/`; only the piece with no break left is cut
        #expect(cutWords("src/ui/tiles", line: 7) == "src/ui/tiles")
        #expect(cutWords("src/Switcher", line: 7) == "src/Switch…")
    }

    @Test func everyPieceOfACutWordFitsALine() {
        let line = 5
        let result = cutWords("abcdefghijkl", line: line)
        #expect(result == "abcd…")
        #expect(result.count <= line)
    }

    @Test func aTitleEndsAtItsCutWordWhenNothingMoreFits() {
        // AppKit would cut "Guide" to nothing and add a second ellipsis
        #expect(TitleElision.endingAtACutWord("Window Manage… Guide", fits: budget(15)) == "Window Manage…")
        #expect(TitleElision.endingAtACutWord("Window Manage… Guide", fits: budget(17)) == "Window Manage… Guide")
        #expect(TitleElision.endingAtACutWord("Window Guide", fits: budget(8)) == "Window Guide")
    }
}
