import AppKit
import Testing
import WindowHopKit
import WindowHopSupport

@testable import WindowHopUI

extension SharedAppState {
    /// The Shorten long titles setting on the tile and the expanded preview
    /// (#144): the string is cut, never the frame, and assistive technology
    /// always reads the whole title.
    @MainActor
    struct TileTitleTruncationTests {
        private let long =
            "windowhop — Sources/WindowHopCore/UI/SwitcherTileView.swift — Sources/WindowHopKit/"
            + "AppearanceOptions.swift — Edited — Untracked — Visual Studio Code"

        private func item(_ title: String) -> SwitcherItem {
            SwitcherItem(
                id: AnyHashable(title), window: nil, title: title,
                appName: "Code", icon: nil, tabCount: nil)
        }

        private func tile(
            _ title: String, _ truncation: TitleTruncation, mode: AppearanceMode = .windowPreviews,
            canvasWidth: CGFloat = 188
        ) -> SwitcherTileView {
            let tile = SwitcherTileView()
            tile.configure(
                item: item(title), mode: mode, showTabCounts: false, canvasWidth: canvasWidth,
                titleTruncation: truncation, preview: nil)
            tile.layoutSubtreeIfNeeded()
            return tile
        }

        @Test(arguments: TitleTruncation.allCases)
        func theTitleFrameAndTileSizeAreTheSameInEveryMode(truncation: TitleTruncation) {
            let end = tile(long, .end)
            let other = tile(long, truncation)

            #expect(other.titleFrameForTesting == end.titleFrameForTesting)
            #expect(other.frame.size == end.frame.size)
        }

        @Test func endShowsTheWholeStringForAppKitToCut() {
            // every word fits a line, or breaks after a `/`, so nothing is cut
            #expect(tile(long, .end).visibleTitleForTesting == long)
        }

        @Test func aCutWordOnTheLastLineKeepsOneEllipsis() {
            // it read "Window Manage……"
            let visible = iconTile("Window Management Guide", .end, iconSize: 48).visibleTitleForTesting
            #expect(visible.hasPrefix("Window Man") && visible.hasSuffix("…"))
            #expect(visible.filter { $0 == "…" }.count == 1)
        }

        private func iconTile(_ title: String, _ truncation: TitleTruncation, iconSize: CGFloat)
            -> SwitcherTileView
        {
            let tile = SwitcherTileView()
            tile.configure(
                item: item(title), mode: .appIcons, showTabCounts: false, canvasWidth: 188,
                iconSize: iconSize, titleTruncation: truncation, preview: nil)
            tile.layoutSubtreeIfNeeded()
            return tile
        }

        /// At the smallest Icon size a word wider than the title zone ends in
        /// the ellipsis on one line instead of splitting across two (#180).
        @Test(arguments: TitleTruncation.allCases)
        func aWordWiderThanTheZoneIsCutNotSplit(truncation: TitleTruncation) {
            let word = "Supercalifragilistic"
            let shown = iconTile(word, truncation, iconSize: 48)
            let oneLine = iconTile("A", truncation, iconSize: 48).titleHeightForTesting

            #expect(shown.visibleTitleForTesting.hasSuffix(TitleElision.ellipsis))
            #expect(word.hasPrefix(shown.visibleTitleForTesting.dropLast()))
            #expect(shown.titleHeightForTesting == oneLine)
        }

        /// A cut title shows in full on hover; a whole one needs no tooltip.
        @Test(arguments: TitleTruncation.allCases)
        func aCutTitleShowsInFullOnHover(truncation: TitleTruncation) {
            #expect(tile(long, truncation).toolTip == long)
            #expect(iconTile("Supercalifragilistic", truncation, iconSize: 48).toolTip == "Supercalifragilistic")
            #expect(tile("Inbox", truncation).toolTip == nil)
        }

        @Test(arguments: TitleTruncation.allCases)
        func aTitleWhoseWordsFitIsUnchangedAtTheDefaultSize(truncation: TitleTruncation) {
            for title in ["Downloads", "Notes.txt — Work", "WindowHop Settings"] {
                #expect(iconTile(title, truncation, iconSize: 88).visibleTitleForTesting == title)
            }
        }

        @Test(arguments: [TitleTruncation.middle, .start], [CGFloat(128), 188, 360])
        func aLongTitleIsCutOnceAndFitsTwoLines(truncation: TitleTruncation, canvasWidth: CGFloat) {
            let visible = tile(long, truncation, canvasWidth: canvasWidth).visibleTitleForTesting

            #expect(visible.components(separatedBy: TitleElision.ellipsis).count == 2)
            #expect(visible.hasSuffix("Code"))
            // the tile's own label, attributes and wrapping, with no line limit
            let height = tile(long, truncation, canvasWidth: canvasWidth).titleHeightForTesting
            #expect(height <= DesignTokens.titleZoneHeight)
        }

        /// Middle fills the first line with the head and puts the ellipsis at
        /// the line break, never a few letters on each side of it (#144 audit).
        /// Titles that differ only in their middle stay apart in Start.
        @Test func middleFillsTheFirstLineThenKeepsTheTail() {
            let first = "windowhop — Sources/WindowHopCore/UI/SwitcherTileView.swift — Visual Studio Code"
            let second = "windowhop — Sources/WindowHopKit/AppearanceOptions.swift — Visual Studio Code"

            let middle = tile(first, .middle).visibleTitleForTesting
            #expect(middle.hasPrefix("windowhop — Sources/"))
            #expect(middle.hasSuffix("— Visual Studio Code"))
            #expect(tile(first, .start).visibleTitleForTesting != tile(second, .start).visibleTitleForTesting)
        }

        @Test(arguments: TitleTruncation.allCases)
        func aTitleThatFitsIsShownUnchanged(truncation: TitleTruncation) {
            #expect(tile("Inbox", truncation).visibleTitleForTesting == "Inbox")
        }

        @Test(arguments: [TitleTruncation.middle, .start])
        func aLongCollisionTitleKeepsItsFolderQualifier(truncation: TitleTruncation) {
            let title = "~/proj/api/services/billing/handlers/invoices — zsh — 120×40 — Work"
            #expect(tile(title, truncation).visibleTitleForTesting.hasSuffix(" — Work"))
        }

        @Test(arguments: TitleTruncation.allCases)
        func theAccessibilityLabelIsTheWholeTitle(truncation: TitleTruncation) {
            let shown = tile(long, truncation)

            #expect(shown.accessibilityLabel()?.contains(long) == true)
        }

        @Test func theCloseConfirmationShowsTheWholeTitle() {
            #expect(SwitcherTileView.closeConfirmationMessage(for: item(long)).contains(long))
        }

        @Test func theExpandedPreviewMapsEachModeToAppKitsOneLineTruncation() {
            #expect(ExpandedPreviewView.lineBreakMode(for: .end) == .byTruncatingTail)
            #expect(ExpandedPreviewView.lineBreakMode(for: .middle) == .byTruncatingMiddle)
            #expect(ExpandedPreviewView.lineBreakMode(for: .start) == .byTruncatingHead)
        }

        @Test(arguments: TitleTruncation.allCases)
        func theExpandedPreviewKeepsTheWholeTitleForAssistiveTechnology(truncation: TitleTruncation) {
            let view = ExpandedPreviewView(frame: .zero)
            view.updateMetadata(item: item(long), titleTruncation: truncation)

            #expect(view.titleLineBreakModeForTesting == ExpandedPreviewView.lineBreakMode(for: truncation))
            #expect((view.accessibilityValue() as? String)?.contains(long) == true)
        }
    }
}
