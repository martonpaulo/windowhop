import Foundation
import Testing

@testable import WindowHopKit

/// A session starts from the windows really on screen (#198).
struct FrontOrderTests {
    private typealias OnScreen = PictureInPictureDetector.OnScreenWindow

    private func frame(_ x: CGFloat) -> CGRect { CGRect(x: x, y: 50, width: 800, height: 600) }

    private func window(_ id: String, pid: pid_t, _ x: CGFloat) -> FrontOrder.Window<String> {
        FrontOrder.Window(id: id, pid: pid, frame: frame(x))
    }

    /// The order after a session starts with `windows` tracked and `screen` in front to back order.
    private func started(
        _ order: MRUOrder<String>, _ windows: [FrontOrder.Window<String>], _ screen: [OnScreen]
    ) -> [String] {
        var order = order
        order.reconcile(with: FrontOrder.read(windows: windows, onScreen: screen, activePID: screen.first?.pid))
        return order.ids
    }

    private func onScreen(pid: pid_t, _ x: CGFloat, layer: Int = 0) -> OnScreen {
        OnScreen(pid: pid, frame: frame(x), layer: layer)
    }

    /// At launch the store finds the windows app by app, in no useful order.
    @Test func theWindowsFoundAtLaunchFollowTheScreen() {
        var order = MRUOrder<String>()
        for id in ["mail", "notes", "editor", "otherSpace"] { order.add(id) }
        let ids = started(
            order, [window("mail", pid: 1, 0), window("notes", pid: 2, 100), window("editor", pid: 3, 200)],
            [onScreen(pid: 3, 200), onScreen(pid: 1, 0), onScreen(pid: 2, 100)])
        #expect(ids == ["editor", "mail", "notes", "otherSpace"])
    }

    /// A busy app never reported its focus change, so the order is one step behind.
    @Test func aMissedFocusEventIsCorrected() {
        var order = MRUOrder<String>()
        for id in ["busy", "mail", "notes"] { order.focused(id) }
        let ids = started(
            order, [window("busy", pid: 1, 0), window("mail", pid: 2, 100), window("notes", pid: 3, 200)],
            [onScreen(pid: 1, 0), onScreen(pid: 3, 200), onScreen(pid: 2, 100)])
        #expect(ids == ["busy", "notes", "mail"])
    }

    /// The stacking order never replaces the order of use: a window in use on
    /// another display can be behind one that was not touched for an hour.
    @Test func usedWindowsKeepTheirOrderAndComeBeforeFoundOnes() {
        var order = MRUOrder<String>()
        order.add("found")
        for id in ["older", "recent"] { order.focused(id) }
        let ids = started(
            order, [window("recent", pid: 1, 0), window("older", pid: 2, 100), window("found", pid: 3, 200)],
            [onScreen(pid: 1, 0), onScreen(pid: 3, 200), onScreen(pid: 2, 100)])
        #expect(ids == ["recent", "older", "found"])
    }

    @Test func twoWindowsThatCannotBeToldApartChangeNothing() {
        var order = MRUOrder<String>()
        for id in ["second", "first"] { order.focused(id) }
        let reading = FrontOrder.read(
            windows: [window("first", pid: 1, 0), window("second", pid: 1, 0)],
            onScreen: [onScreen(pid: 1, 0), onScreen(pid: 1, 0)], activePID: 1)
        #expect(reading == FrontOrder.Reading(frontToBack: [], front: nil))
        order.reconcile(with: reading)
        #expect(order.ids == ["first", "second"])
    }

    /// In the moment after a switch, macOS can still name the app before it.
    @Test func sourcesThatDisagreeNameNoFrontWindow() {
        let windows = [window("new", pid: 1, 0), window("old", pid: 2, 100)]
        let screen = [onScreen(pid: 1, 0), onScreen(pid: 2, 100)]
        #expect(FrontOrder.read(windows: windows, onScreen: screen, activePID: 2).front == nil)
        #expect(FrontOrder.read(windows: windows, onScreen: screen, activePID: nil).front == nil)
        #expect(FrontOrder.read(windows: windows, onScreen: screen, activePID: 1).front == "new")
    }

    @Test func aFloatingPanelOrAnUnknownDialogIsNeverTheFrontWindow() {
        let windows = [window("document", pid: 1, 0)]
        let panel = [onScreen(pid: 9, 300, layer: 3), onScreen(pid: 1, 0)]
        #expect(FrontOrder.read(windows: windows, onScreen: panel, activePID: 1).front == "document")
        let dialog = [onScreen(pid: 1, 500), onScreen(pid: 1, 0)]
        #expect(FrontOrder.read(windows: windows, onScreen: dialog, activePID: 1).front == nil)
    }
}
