import Foundation
import Testing
import WindowHopTestSupport

@testable import WindowHopKit

extension SharedAppState {
    /// A whole session against a Mac of plain values (#191).
    @MainActor
    final class SwitcherSessionTests {
        private let isolated: IsolatedPreferences
        private let host = FakeHost()
        private let session: SwitcherSession<FakeHost>
        private var preferences: Preferences { isolated.preferences }
        private let revealDelay: TimeInterval = 0.15
        private let dwell: TimeInterval = 3

        init() throws {
            isolated = try IsolatedPreferences()
            session = SwitcherSession(host: host, preferences: isolated.preferences)
            session.setEnabled(true)
            host.windows = ["A", "B", "C"]
        }

        isolated deinit { isolated.remove() }

        private func openRevealed() {
            session.handle(.trigger(backward: false))
            host.fireTimer(after: revealDelay)
        }

        @Test func aQuickTapActivatesThePreviousWindowAndDrawsNothing() {
            session.handle(.trigger(backward: false))
            #expect(host.keys.mode == .sessionHeld)
            session.handle(.modifierReleased)
            host.fireTimer(after: revealDelay)
            #expect(host.calls == ["hide", "end previews", "activate B"])
        }

        @Test func aHeldSessionIsDrawnAfterTheDelayWithTheSelectionOfThatMoment() {
            session.handle(.trigger(backward: false))
            session.handle(.step(backward: false, isRepeat: false))
            #expect(host.calls.isEmpty)
            host.fireTimer(after: revealDelay)
            #expect(host.calls == ["show 2", "previews ABC"])
            #expect(host.keys.windowShortcutKeyCodes.count == 3)
        }

        @Test func openWindowHopIsDrawnAtOnceAndWatchesNoModifier() {
            session.handle(.openPersistent)
            #expect(host.keys.mode == .sessionSticky)
            #expect(host.calls.first == "show 1")
            #expect(host.liveTimers.isEmpty)
        }

        @Test(arguments: [SwitcherInputEvent.escape, .returnKey, .modifierReleased])
        func everyEndGivesEverythingBack(_ event: SwitcherInputEvent) {
            openRevealed()
            session.handle(event)
            #expect(!session.isActive)
            #expect(host.keys.mode == .watching)
            #expect(!host.watchesClicks)
            #expect(host.liveTimers.isEmpty)
            #expect(host.shown.isEmpty)
        }

        @Test func aTriggerWithNoWindowLeavesTheKeysFree() {
            host.windows = []
            session.handle(.trigger(backward: false))
            #expect(!session.isActive)
            #expect(host.keys.mode == .watching)
            #expect(host.calls.isEmpty)
        }

        @Test func aMissedReleaseIsNoticed() {
            openRevealed()
            host.fireTimer(after: SwitcherSession<FakeHost>.modifierCheckInterval)
            #expect(session.isActive)
            host.modifierIsDown = false
            host.fireTimer(after: SwitcherSession<FakeHost>.modifierCheckInterval)
            #expect(host.calls.last == "activate B")
        }

        @Test func aLetterActivatesItsWindowAndAnUnknownOneDoesNothing() throws {
            openRevealed()
            session.handle(.windowShortcut(keyCode: -1))
            #expect(session.isActive)
            let key = try #require(session.entries[2].shortcut?.keyCode)
            session.handle(.windowShortcut(keyCode: key))
            #expect(host.calls.last == "activate C")
        }

        @Test func aWindowThatClosedIsNotActivated() {
            session.handle(.trigger(backward: false))
            host.windows = ["A", "C"]
            session.handle(.modifierReleased)
            #expect(!host.calls.contains("activate B"))
        }

        // MARK: Typing (#208)

        private func type(_ text: String) {
            var search = WindowSearch()
            search.type(text)
            session.handle(.search(search))
        }

        @Test func typingShowsWhatItFindsWithTheBestMatchSelected() {
            host.windows = ["Report", "Budget 2026", "Café budget", "Mail"]
            openRevealed()
            type("BUDGET")
            #expect(host.shown == ["Budget 2026", "Café budget"])
            #expect(host.search == ShownSearch(text: "BUDGET", listedCount: 4))
            session.handle(.step(backward: false, isRepeat: false))
            #expect(host.calls.last == "select 1")
            type("cafe")
            #expect(host.shown == ["Café budget"])
            session.handle(.modifierReleased)
            #expect(host.calls.last == "activate Café budget")
        }

        @Test func aWindowIsFoundByItsAppToo() {
            openRevealed()
            type("app of c")
            #expect(host.shown == ["C"])
        }

        @Test func aLetterDrawsAPanelThatWaitedForItsDelay() {
            session.handle(.trigger(backward: false))
            type("c")
            #expect(host.shown == ["C"])
            #expect(host.calls == ["show 0", "previews ABC"], "every window gets its preview, found or not")
        }

        @Test func withTheTextGoneTheListAndTheSelectionAreBack() {
            openRevealed()
            session.handle(.step(backward: false, isRepeat: false))
            type("a")
            #expect(host.shown == ["A", "B", "C"], "«App» holds the letter")
            type("app of b")
            #expect(host.shown == ["B"])
            type("")
            #expect(host.shown == ["A", "B", "C"])
            #expect(host.search == nil)
            #expect(host.calls.last == "update 2")
        }

        @Test(arguments: [SwitcherInputEvent.modifierReleased, .returnKey])
        func withNoMatchTheSessionStaysAndItsEndSwitchesNowhere(_ event: SwitcherInputEvent) {
            openRevealed()
            type("xyz")
            #expect(session.isActive)
            #expect(host.shown.isEmpty)
            session.handle(.step(backward: false, isRepeat: false))
            session.handle(.deleteKey)
            session.handle(event)
            #expect(!session.isActive)
            #expect(!host.calls.contains { $0.hasPrefix("activate") || $0.hasPrefix("ask") })
        }

        @Test func aLetterOfAWindowTheSearchHidesDoesNothing() throws {
            openRevealed()
            let hidden = try #require(session.entries[0].shortcut?.keyCode)
            let found = try #require(session.entries[2].shortcut)
            #expect(found.label.hasPrefix("⌥"))
            type("app of c")
            #expect(session.entries.first?.shortcut == found, "a window keeps its letter")
            session.handle(.windowShortcut(keyCode: hidden))
            #expect(session.isActive)
            session.handle(.windowShortcut(keyCode: found.keyCode))
            #expect(host.calls.last == "activate C")
        }

        @Test func aWindowThatOpensOrClosesFollowsTheSearch() {
            openRevealed()
            type("app of d")
            #expect(host.shown.isEmpty)
            host.windows = ["D", "A", "B", "C"]
            session.windowsChanged()
            #expect(host.shown == ["D"])
            #expect(host.calls.last == "update 0")
            host.windows = ["A", "B", "C"]
            session.windowsChanged()
            #expect(session.isActive, "the text can still change")
            host.windows = []
            session.windowsChanged()
            #expect(!session.isActive)
        }

        @Test func aNewSessionHasNoText() {
            openRevealed()
            type("app of c")
            session.handle(.escape)
            openRevealed()
            #expect(host.shown == ["A", "B", "C"])
            #expect(host.search == nil)
        }

        /// The switch after a search goes back to the window the person came from.
        @Test func aQuickSwitchAfterASearchReturns() {
            openRevealed()
            type("app of c")
            session.handle(.modifierReleased)
            session.handle(.trigger(backward: false))
            session.handle(.modifierReleased)
            #expect(host.calls.last == "activate A")
        }

        // MARK: Two quick switches (#177)

        private func quickTap(after time: TimeInterval) {
            host.now += time
            session.handle(.trigger(backward: false))
            session.handle(.modifierReleased)
        }

        @Test func twoQuickTapsReturnToTheFirstWindow() {
            quickTap(after: 0)
            quickTap(after: 0.05)
            #expect(host.calls.filter { $0.hasPrefix("activate") } == ["activate B", "activate A"])
        }

        @Test func aTapAlsoReturnsWhileTheAppIsInFrontAndItsWindowIsNotReported() {
            host.processes = ["B": 8]
            quickTap(after: 0)
            host.frontmostProcessID = 8
            quickTap(after: 0.5)
            #expect(host.calls.last == "activate A")
        }

        @Test func aSwitchThatMacOSRefusedCanBeRepeated() {
            host.processes = ["B": 8]
            quickTap(after: 0)
            quickTap(after: 0.5)
            #expect(host.calls.last == "activate B")
        }

        @Test func aWindowThatCameInFrontMeanwhileIsTheOrigin() {
            quickTap(after: 0)
            host.windows = ["C", "A", "B"]
            quickTap(after: 0.05)
            #expect(host.calls.last == "activate A")
        }

        @Test func theCurrentAppListFollowsASwitchOnItsWay() {
            host.processes = ["B": 8]
            quickTap(after: 0)
            host.now += 0.05
            session.handle(.triggerCurrentApp(backward: false))
            #expect(host.scopes.last == .application(pid: 8))
        }

        // MARK: Changes while open

        @Test func aNewWindowJoinsAtTheEndAndNothingMoves() {
            openRevealed()
            host.windows = ["D", "C", "B", "A"]
            session.windowsChanged()
            #expect(host.shown == ["A", "B", "C", "D"])
            #expect(host.calls.contains("more previews D"))
            #expect(host.calls.last == "update 1")
        }

        @Test func aSecondTriggerStepsThroughTheSameList() {
            openRevealed()
            host.windows = ["C", "A", "B"]
            session.handle(.trigger(backward: false))
            #expect(session.entries.map(\.name) == ["A", "B", "C"])
            #expect(host.calls.last == "select 2")
        }

        @Test func aWindowOfAChangingSpaceStays() {
            openRevealed()
            host.offList = ["B"]
            session.windowsChanged()
            #expect(host.shown == ["A", "B", "C"])
        }

        @Test func theLastWindowClosingEndsTheSession() {
            openRevealed()
            host.windows = []
            session.windowsChanged()
            #expect(!session.isActive)
            #expect(host.keys.mode == .watching)
        }

        // MARK: Enlarged preview

        @Test func theEnlargedPreviewOpensForTheWindowThatStaysSelected() {
            preferences.appearanceMode = .windowPreviews
            openRevealed()
            let first = host.liveTimers.filter { $0.delay == dwell }
            session.handle(.step(backward: false, isRepeat: false))
            #expect(first.allSatisfy { !$0.isValid })
            // a refresh that keeps the selection does not start the wait again
            let second = host.liveTimers.filter { $0.delay == dwell }
            session.windowsChanged()
            #expect(second.count == 1 && second[0].isValid)
            host.fireTimer(after: dwell)
            #expect(host.calls.last == "expand C")
            #expect(session.expandsPreview(of: "C"))
            #expect(!session.expandsPreview(of: "B"))
        }

        @Test func appIconsHaveNoEnlargedPreview() {
            openRevealed()
            #expect(!host.liveTimers.contains { $0.delay == dwell })
        }

        // MARK: Closing

        @Test func theCloseQuestionGetsTheKeysAndTheSessionReturns() {
            openRevealed()
            host.whileAsking = { [host] in host.windows = ["A", "C"] }
            session.handle(.deleteKey)
            #expect(host.keys.mode == .passthrough)
            #expect(!host.calls.contains("ask B"))
            host.runPendingActions()
            #expect(host.calls.suffix(3) == ["ask B", "update 1", "again"])
            #expect(host.keys.mode == .sessionSticky)
            #expect(session.entries.map(\.name) == ["A", "C"])
        }

        @Test func aCloseQuestionBeforeTheRevealDrawsThePanelsAfterIt() {
            session.handle(.trigger(backward: false))
            session.handle(.deleteKey)
            host.runPendingActions()
            #expect(host.calls.contains("show 1"))
        }

        @Test func aSessionThatEndedIsNotRevivedByItsQuestion() {
            openRevealed()
            session.handle(.deleteKey)
            session.setEnabled(false)
            host.runPendingActions()
            #expect(!host.calls.contains("ask B"))
            #expect(host.keys.mode == .off)
        }

        @Test func aSessionThatEndsDuringItsQuestionStaysEnded() {
            openRevealed()
            session.handle(.deleteKey)
            host.whileAsking = { [session] in session.setEnabled(false) }
            host.runPendingActions()
            #expect(!host.calls.contains("again"))
            #expect(host.keys.mode == .off)
        }

        // MARK: Other ways in and out

        @Test func settingsOpenOnceTheSessionIsGone() {
            openRevealed()
            session.handle(.openSettings)
            #expect(!session.isActive)
            #expect(!host.calls.contains("settings"))
            host.runPendingActions()
            #expect(host.calls.last == "settings")
        }

        @Test func theCurrentAppListNeedsAnAppInFront() {
            host.frontmostProcessID = nil
            session.handle(.triggerCurrentApp(backward: false))
            #expect(!session.isActive)
            host.frontmostProcessID = 7
            session.handle(.triggerCurrentApp(backward: false))
            #expect(session.isActive)
        }

        private func readTabs() {
            preferences.appTabsEnabled = true
            preferences.appTabsShortcut = .optionTab
            session.handle(.openAppTabs)
        }

        @Test func theTabsListOpensWithItsOwnStartAndNoPreview() {
            readTabs()
            #expect(!session.isActive)
            host.answerTabs(["A1", "A2", "B1"], selecting: 2)
            #expect(host.calls == ["show 2"])
            // a closed window takes its tabs with it, and no tab joins
            host.windows = ["B", "D"]
            session.windowsChanged()
            #expect(host.shown == ["B1"])
        }

        @Test func theTabsListDoesNotOpenOverAnotherApp() {
            readTabs()
            host.frontmostProcessID = 8
            host.answerTabs(["A1"], selecting: 0)
            #expect(!session.isActive)
        }

        @Test func theTabsListDoesNotReplaceASessionStartedMeanwhile() {
            readTabs()
            session.handle(.openPersistent)
            host.answerTabs(["A1"], selecting: 0)
            #expect(session.entries.map(\.name) == ["A", "B", "C"])
        }
    }
}
