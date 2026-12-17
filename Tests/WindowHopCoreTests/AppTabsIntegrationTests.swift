import AppKit
import Testing
import WindowHopCore
import WindowHopSupport
import WindowHopTestSupport

@testable import WindowHopAccessibility
@testable import WindowHopCapture
@testable import WindowHopKit
@testable import WindowHopUI

/// The tabs list's shortcut in the event tap (#192).
struct AppTabsInterceptionTests {
    private static let keyT: Int64 = 17
    private static let flags: CGEventFlags = [.maskControl, .maskAlternate]

    private func watching(appTabs: Bool = true) -> EventTapInterceptionState {
        EventTapInterceptionState(
            mode: .watching, holdModifier: .maskCommand, persistentShortcut: .optionTab,
            currentAppShortcut: .commandGrave,
            appTabsShortcut: appTabs ? PersistentShortcut(keyCode: Self.keyT, modifiers: Self.flags) : nil)
    }

    @Test func theChordPassesWhileTheListIsOff() {
        var state = watching(appTabs: false)
        #expect(state.decide(type: .keyDown, keyCode: Self.keyT, flags: Self.flags) == .pass)
        #expect(state.decide(type: .keyUp, keyCode: Self.keyT, flags: Self.flags) == .pass)
    }

    /// No session exists until the tabs are read, so every other key still
    /// reaches the app in front.
    @Test func theChordIsConsumedAndStartsNoSessionYet() {
        var state = watching()
        #expect(
            state.decide(type: .keyDown, keyCode: Self.keyT, flags: Self.flags)
                == EventTapDecision(disposition: .consume, input: .openAppTabs))
        #expect(state.mode == .watching)
        #expect(state.decide(type: .keyDown, keyCode: KeyCode.returnKey, flags: []) == .pass)
        #expect(state.decide(type: .keyUp, keyCode: Self.keyT, flags: []) == .consume)
    }

    @Test func theOpenListOwnsItsKeysWithAndWithoutItsModifiers() {
        for flags in [CGEventFlags(), Self.flags] {
            var opened = watching()
            let didBegin = opened.beginAppTabsSession()
            #expect(didBegin)
            #expect(opened.mode == .sessionSticky)
            for (keyCode, input) in [
                (KeyCode.escape, SwitcherInputEvent.escape), (KeyCode.returnKey, .returnKey),
                (KeyCode.space, .spaceKey), (KeyCode.downArrow, .arrow(.down)),
                (KeyCode.grave, .step(backward: true, isRepeat: false)),
            ] {
                // each key on its own: the first three end the session
                var state = opened
                #expect(
                    state.decide(type: .keyDown, keyCode: keyCode, flags: flags)
                        == EventTapDecision(disposition: .consume, input: input))
            }
            // a second press of the button neither closes nor reopens the list
            #expect(opened.decide(type: .keyDown, keyCode: Self.keyT, flags: Self.flags) == .consume)
        }
    }

    @Test func theListDoesNotStartOverAnotherSessionOrAStoppedTap() {
        var held = watching()
        _ = held.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
        let beganOverSession = held.beginAppTabsSession()
        #expect(!beganOverSession)
        #expect(held.mode == .sessionHeld)
        #expect(held.sessionKind == .allWindows)

        var off = watching()
        off.reset()
        let beganWhileOff = off.beginAppTabsSession()
        #expect(!beganWhileOff)
    }

    /// The next switcher session is not a tabs list.
    @Test func theSwitcherAfterTheListIsAnOrdinarySession() {
        var state = watching()
        _ = state.beginAppTabsSession()
        state.mode = .watching
        #expect(
            state.decide(type: .keyDown, keyCode: KeyCode.tab, flags: .maskCommand)
                == EventTapDecision(disposition: .consume, input: .trigger(backward: false)))
        #expect(state.sessionKind == .allWindows)
    }
}

extension SharedAppState {
    /// The tabs list's rows (#192).
    @MainActor
    struct AppTabsRowTests {
        private static let button = AXUIElementCreateApplication(1)

        private func window() -> SwitcherItem {
            SwitcherItem(
                id: "window", window: nil, title: "Window", appName: "Browser", icon: nil, tabCount: 3)
        }

        @Test func aTabRowShowsTheTabAndCannotClose() {
            let item = WindowStore.item(
                for: window(),
                tab: WindowStore.TabRead(
                    element: Self.button, title: "Inbox - Memory usage - 14.4 MB", isSelected: false))

            #expect(item.displayTitle == "Inbox")
            #expect(item.tab == Self.button)
            #expect(item.tabCount == nil)
            #expect(!item.isClosable)
        }

        @Test func anUntitledTabTakesTheAppName() {
            let read = WindowStore.TabRead(element: Self.button, title: "", isSelected: false)
            #expect(WindowStore.item(for: window(), tab: read).displayTitle == "Browser")
        }

        @Test func aWindowRowKeepsItsIdentityAndCannotCloseEither() {
            let item = WindowStore.item(for: window(), tab: nil)
            #expect(item.id == AnyHashable("window"))
            #expect(item.displayTitle == "Window")
            #expect(item.tab == nil)
            #expect(!item.isClosable)
        }

        /// Tiles are pooled between the switcher and the tabs list, so the
        /// Close control must leave and return with the entry.
        @Test func aPooledTileLosesAndRegainsItsCloseControl() throws {
            let tile = SwitcherTileView()
            func show(_ item: SwitcherItem) {
                tile.configure(item: item, mode: .list, showTabCounts: false, canvasWidth: 188, preview: nil)
            }
            let hover = try #require(
                NSEvent.enterExitEvent(
                    with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                    context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))

            show(WindowStore.item(for: window(), tab: nil))
            tile.mouseEntered(with: hover)
            #expect(tile.closeControlForTesting.isHidden)
            #expect(tile.accessibilityCustomActions()?.isEmpty == true)

            show(window())
            tile.mouseEntered(with: hover)
            #expect(!tile.closeControlForTesting.isHidden)
            #expect(tile.accessibilityCustomActions()?.count == 1)
        }

        /// Nothing is read for a window with no accessibility element.
        @Test func windowsWithNoElementHaveNoTabs() {
            let reads = WindowStore.tabReads(of: [nil, nil], source: .browserTabStrip)
            #expect(reads.map(\.count) == [0, 0])
        }

        /// The list is drawn as List whatever style is chosen, and the next
        /// session takes the chosen style again.
        @Test func theListIgnoresTheChosenStyle() throws {
            let isolated = try IsolatedPreviews()
            defer { isolated.remove() }
            let panel = SwitcherPanel(
                preferences: isolated.preferences, previews: PreviewProvider(preferences: isolated.preferences))
            let items = [window(), window()]

            panel.fixedStyle = .list
            panel.update(items: items, selectedIndex: 0)
            #expect(panel.columnsPerRow == 1)
            let listHeight = panel.frame.height

            panel.fixedStyle = nil
            panel.update(items: items, selectedIndex: 0)
            #expect(panel.frame.height > listHeight, "App Icons tiles are taller than two rows")
        }
    }
}
