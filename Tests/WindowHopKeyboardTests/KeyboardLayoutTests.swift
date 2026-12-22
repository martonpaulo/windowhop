import Carbon.HIToolbox
import Foundation
import Testing
import WindowHopKit

@testable import WindowHopKeyboard

/// The live translator. Installed Apple layouts are read by identifier without
/// selecting or enabling them, and nothing asserts the machine's own layout.
/// Text Input Sources answer on the main thread, where XCTest ran every test.
@MainActor
struct KeyboardLayoutTests {
    private func layout(_ identifier: String) throws -> TISInputSource {
        try #require(
            KeyboardLayout.installedLayout(identifier: identifier),
            "\(identifier) is not installed")
    }

    private func characters(_ keyCodes: [UInt16], in identifier: String) throws -> [String?] {
        let source = try layout(identifier)
        return keyCodes.map { KeyboardLayout.character(forKeyCode: $0, in: source) }
    }

    @Test func installedLayoutsTranslatePhysicalKeys() throws {
        #expect(try characters([0, 6, 12], in: "com.apple.keylayout.US") == ["a", "z", "q"])
        #expect(try characters([6, 16], in: "com.apple.keylayout.German") == ["y", "z"])
        #expect(try characters([0, 12], in: "com.apple.keylayout.French") == ["q", "a"])
    }

    /// A dead key (French ^, key code 33) names itself rather than returning
    /// an empty string that waits for the next key.
    @Test func deadKeyTranslatesToItsOwnCharacter() throws {
        #expect(try characters([33], in: "com.apple.keylayout.French") == ["^"])
    }

    /// What each key types into a search (#208): Shift counts, a dead key is known as one,
    /// and a key that types no text is not there.
    @Test func typingKeysFollowTheLayout() throws {
        let american = KeyboardLayout.typingKeys(in: try layout("com.apple.keylayout.US"))
        #expect(american[0] == TypingKey(plain: "a", shifted: "A"))
        #expect(american[20] == TypingKey(plain: "3", shifted: "#"))
        for key in [KeyCode.space, KeyCode.tab, KeyCode.escape, KeyCode.delete, KeyCode.leftArrow, 122] {
            #expect(american[key] == nil, "\(key)")
        }
        let french = KeyboardLayout.typingKeys(in: try layout("com.apple.keylayout.French"))
        #expect(french[0]?.plain == "q")
        #expect(french[33]?.plain == "", "^ waits for a letter")
        let russian = KeyboardLayout.typingKeys(in: try layout("com.apple.keylayout.Russian"))
        #expect(russian[0]?.plain == "ф")
    }

    /// It is read on main as each session opens, so it must stay far below a frame.
    @Test func readingTheTypingKeysIsQuick() {
        let start = ContinuousClock.now
        for _ in 0..<10 { _ = KeyboardLayout.current.typingKeys() }
        let each = (ContinuousClock.now - start) / 10
        #expect(each < .milliseconds(8), "\(each)")
    }

    @Test func currentLayoutOnMainReturnsNilOrOneCharacter() {
        let character = KeyboardLayout.current.character(forKeyCode: 0)
        if let character {
            #expect(character.count == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func currentLayoutOffMainReturnsNil() async {
        await withCheckedContinuation { done in
            DispatchQueue.global().async {
                #expect(KeyboardLayout.current.character(forKeyCode: 0) == nil)
                done.resume()
            }
        }
    }
}
