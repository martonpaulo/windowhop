import Foundation
import Testing

@testable import WindowHopKit

/// The letters a switcher session hands its tiles (#139). Every layout is a
/// fixture passed explicitly, so nothing reads the machine's input source.
struct WindowShortcutsTests {
    private struct FixtureLayout: KeyLabelSource {
        let characters: [UInt16: String]
        func character(forKeyCode keyCode: UInt16) -> String? { characters[keyCode] }
    }

    private func labels(_ layout: KeyLabelSource = ANSIKeyLabels(), excluding: Set<Int64> = []) -> [String] {
        WindowShortcutAllocator.availableKeys(labels: layout, excluding: excluding).map(\.label)
    }

    @Test func ansiOrderIsRightHandFirstWithoutTheReflexKeys() {
        #expect(labels() == "JKLUIOPMNYTGBVCXZASDFRE".map(String.init))
    }

    /// French AZERTY: code 0 types Q, code 6 types W, code 12 types A. Q and W
    /// are left out by label, and code 12 by position although it types A.
    @Test func reflexKeysAreExcludedByLabelAndByPosition() {
        var characters: [UInt16: String] = [:]
        for code in WindowShortcutAllocator.preferredKeyCodes {
            characters[UInt16(code)] = KeyCodeNames.printableName(for: code)?.lowercased()
        }
        characters[0] = "q"
        characters[6] = "w"
        characters[12] = "a"
        let keys = WindowShortcutAllocator.availableKeys(labels: FixtureLayout(characters: characters))
        #expect(!keys.contains { ["Q", "W", "H"].contains($0.label) })
        #expect(!keys.contains { [0, 6, 12, 13, 4].contains($0.keyCode) })
    }

    @Test func germanLayoutRelabelsYAndZ() {
        var characters: [UInt16: String] = [:]
        for code in WindowShortcutAllocator.preferredKeyCodes {
            characters[UInt16(code)] = KeyCodeNames.printableName(for: code)?.lowercased()
        }
        characters[6] = "y"
        characters[16] = "z"
        let keys = WindowShortcutAllocator.availableKeys(labels: FixtureLayout(characters: characters))
        #expect(keys.first { $0.keyCode == 16 }?.label == "Z")
        #expect(keys.first { $0.keyCode == 6 }?.label == "Y")
    }

    @Test func keysWithoutASingleLetterAreSkipped() {
        let layout = FixtureLayout(characters: [38: "j", 40: "1", 37: ";", 32: "ab", 34: " "])
        #expect(labels(layout) == ["J"])
    }

    @Test func excludedKeyCodesAreSkipped() {
        #expect(labels(excluding: [38]).first == "K")
    }

    @Test func exhaustionLeavesTheRemainingTilesWithoutALetter() {
        var session = WindowShortcutSession<Int>(keys: WindowShortcutAllocator.availableKeys(labels: ANSIKeyLabels()))
        let assigned = session.assign(Array(0..<30))
        #expect(assigned.count == 23)
        #expect((23..<30).allSatisfy { assigned[$0] == nil })
        #expect(assigned[0]?.label == "J")
        #expect(assigned[22]?.label == "E")
    }

    @Test func assignmentIsDeterministic() {
        let keys = WindowShortcutAllocator.availableKeys(labels: ANSIKeyLabels())
        var first = WindowShortcutSession<Int>(keys: keys)
        var second = WindowShortcutSession<Int>(keys: keys)
        #expect(first.assign([5, 3, 9]) == second.assign([5, 3, 9]))
    }

    @Test func survivorsKeepTheirLettersAndReleasedOnesWaitForExhaustion() {
        let keys = Array(WindowShortcutAllocator.availableKeys(labels: ANSIKeyLabels()).prefix(3))  // J K L
        var session = WindowShortcutSession<String>(keys: keys)
        _ = session.assign(["a", "b"])
        // b closes, c appears: c takes the unused L, not b's K
        var assigned = session.assign(["a", "c"])
        #expect(assigned["a"]?.label == "J")
        #expect(assigned["c"]?.label == "L")
        // every key has now been used: d reuses the released K
        assigned = session.assign(["a", "c", "d"])
        #expect(assigned["d"]?.label == "K")
        #expect(assigned["a"]?.label == "J")
    }

    @Test func anEmptyListAssignsNothing() {
        var session = WindowShortcutSession<Int>(keys: WindowShortcutAllocator.availableKeys(labels: ANSIKeyLabels()))
        #expect(session.assign([]).isEmpty)
    }

    // MARK: - State machine

    @Test func aLetterActivatesItsTileInHeldAndStickySessions() {
        var held = SwitcherState()
        _ = held.trigger(backward: false, itemCount: 4)
        #expect(held.shortcutPressed(index: 3) == .activate(index: 3))
        #expect(!held.isActive)

        var sticky = SwitcherState()
        _ = sticky.openPersistent(itemCount: 4)
        #expect(sticky.shortcutPressed(index: 2) == .activate(index: 2))
        #expect(!sticky.isActive)
    }

    @Test func aLetterDoesNothingWhenInactiveConfirmingOrOutOfRange() {
        var inactive = SwitcherState()
        #expect(inactive.shortcutPressed(index: 0) == .none)

        var confirming = SwitcherState()
        _ = confirming.trigger(backward: false, itemCount: 4)
        _ = confirming.deleteKey()
        #expect(confirming.shortcutPressed(index: 0) == .none)
        #expect(confirming.phase == .confirming)

        var outOfRange = SwitcherState()
        _ = outOfRange.trigger(backward: false, itemCount: 2)
        #expect(outOfRange.shortcutPressed(index: 2) == .none)
        #expect(outOfRange.isActive)
    }
}
