import Foundation
import Testing

@testable import WindowHopKit

struct TitleResolverTests {
    @Test func windowTitleWins() {
        #expect(
            TitleResolver.resolve(axTitle: "Report.pdf", documentPath: "/tmp/Other.txt", appName: "Preview")
                == "Report.pdf")
    }

    @Test func emptyTitleFallsBackToDocumentName() {
        #expect(
            TitleResolver.resolve(axTitle: "", documentPath: "/Users/me/Notes/Groceries.md", appName: "Editor")
                == "Groceries.md")
    }

    @Test func whitespaceTitleFallsBack() {
        #expect(TitleResolver.resolve(axTitle: "  \n ", documentPath: nil, appName: "Slack") == "Slack")
    }

    @Test func nilEverythingYieldsEmptyString() {
        #expect(TitleResolver.resolve(axTitle: nil, documentPath: nil, appName: nil) == "")
    }

    @Test func percentEncodedDocumentNameIsDecoded() {
        #expect(
            TitleResolver.resolve(axTitle: nil, documentPath: "file:///tmp/My%20Doc.txt", appName: "App")
                == "My Doc.txt")
    }

    @Test func unicodeTitlesPassThroughUnchanged() {
        for title in ["日本語のタイトル", "🚀 Deploy — prod", "עברית מימין לשמאל", "café ☕️"] {
            #expect(TitleResolver.resolve(axTitle: title, documentPath: nil, appName: "App") == title)
        }
    }

    /// A chat app can name its window after the start of a message (AltTab d0336cdf).
    @Test func aTitleWithLineBreaksIsOneLine() {
        let title = TitleResolver.resolve(
            axTitle: "Release notes\n\n  Version 3 \r\nis out", documentPath: nil, appName: "Chat")
        #expect(title == "Release notes Version 3 is out")
    }

    @Test func aTitleWithoutABreakKeepsItsSpaces() {
        #expect(TitleResolver.resolve(axTitle: " a  b ", documentPath: nil, appName: nil) == " a  b ")
    }

    /// The preview is found although only one side still has the break.
    @Test func theWindowServersTitleWithABreakIsTheSameTitle() {
        #expect(PreviewMatcher.titleRelation("Release notes Version 3", "Release notes\nVersion 3") == .equal)
    }
}
