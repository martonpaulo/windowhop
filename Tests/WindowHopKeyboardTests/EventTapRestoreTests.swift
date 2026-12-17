import CoreFoundation
import Testing

@testable import WindowHopKeyboard

/// A tap macOS refused is made at the next chance (AltTab a6942d8b, 44d6a855).
/// The port is a plain one, so no test taps the machine's keyboard.
@MainActor
struct EventTapRestoreTests {
    @Test func aRefusedTapIsMadeLaterAndWatchesAtOnce() {
        var port: CFMachPort?
        let tap = EventTap(createTap: { _ in port })
        #expect(!tap.start())
        tap.restore()
        #expect(tap.mode == .off, "there is still no tap")

        port = CFMachPortCreate(nil, nil, nil, nil)
        tap.restore()
        #expect(tap.mode == .watching)
        tap.stop()
    }

    @Test func restoringAWorkingTapKeepsItsSession() {
        let tap = EventTap(createTap: { _ in CFMachPortCreate(nil, nil, nil, nil) })
        #expect(tap.start())
        tap.mode = .sessionHeld
        tap.restore()
        #expect(tap.mode == .sessionHeld)
        tap.stop()
    }
}
