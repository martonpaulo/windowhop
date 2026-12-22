// Presses the real keys in a running WindowHop and reads what macOS then shows (#212): a switch to
// another window, the live previews, a search (#208), and a close through its question. Accessibility and Screen
// Recording come from the shell that runs it, which GitHub's macOS runners allow, so CI proves on each
// processor what a test with fakes cannot. The windows are its own: `live-switch --windows` is a second
// process with two of them, because TextEdit opens no document on GitHub's Intel runner.
//
//   make live-switch
import AppKit
import ApplicationServices

/// The processes it starts, so a failure leaves none running.
var started: [Process] = []

func stop(_ message: String) -> Never {
    print("live switch: \(message)")
    for process in started { process.terminate() }
    exit(1)
}

setlinebuf(stdout)
guard ProcessInfo.processInfo.environment["CI"] == "true" else {
    stop("it presses keys and opens windows, so it runs only in CI")
}
let arguments = CommandLine.arguments
let first = "Budget 2026"
let second = "Travel plan"
if arguments.dropFirst() == ["--windows"] { showWindows() }

/// The app whose windows are switched. The second window opens last, so it is in front.
func showWindows() -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let windows = [first, second].enumerated().map { index, title in
        let window = NSWindow(
            contentRect: NSRect(x: 100 + index * 80, y: 200, width: 640, height: 400),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.contentView = NSTextField(labelWithString: "A line of \(title)")
        return window
    }
    DispatchQueue.main.async {
        app.activate(ignoringOtherApps: true)
        for window in windows { window.makeKeyAndOrderFront(nil) }
    }
    app.run()
    exit(0)
}

guard arguments.count == 3 else { stop("usage: live-switch <WindowHop.app> <folder>") }
guard let bundle = Bundle(path: arguments[1]), let binary = bundle.executableURL,
    let domain = bundle.bundleIdentifier
else { stop("\(arguments[1]) is not an app") }
let pictures = URL(fileURLWithPath: arguments[2])

@discardableResult
func run(_ tool: String, _ toolArguments: [String]) -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = toolArguments
    guard (try? process.run()) != nil else { stop("\(tool) did not start") }
    process.waitUntilExit()
    return process.terminationStatus
}

/// Waits until `condition` holds, for at most `seconds`.
func waitUntil(_ what: String, seconds: Double = 30, _ condition: () -> Bool) {
    let end = Date(timeIntervalSinceNow: seconds)
    while !condition() {
        if Date() > end {
            picture("failed")
            let isCommandDown = CGEventSource.keyState(.combinedSessionState, key: commandKey)
            print("Command is down: \(isCommandDown), may post keys: \(CGPreflightPostEventAccess())")
            sample()
            stop("\(what) did not happen within \(Int(seconds)) s; in front: \(frontWindow() ?? "nothing")")
        }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
    }
    print("ok: \(what)")
}

/// What each thread of WindowHop does.
@discardableResult
func sample() -> String {
    guard let process = started.dropFirst().last else { return "" }
    run("/usr/bin/sample", ["\(process.processIdentifier)", "1", "-file", file("sample.txt")])
    return (try? String(contentsOfFile: file("sample.txt"), encoding: .utf8)) ?? ""
}

func finish() -> Never {
    for process in started { process.terminate() }
    print("live switch: ok on \(ProcessInfo.processInfo.operatingSystemVersionString)")
    exit(0)
}

func picture(_ name: String) {
    run("/usr/sbin/screencapture", ["-x", file("\(name).png")])
}

func file(_ name: String) -> String { pictures.appendingPathComponent(name).path }

// MARK: - What macOS shows

func value<T>(_ element: AXUIElement, _ attribute: String) -> T? {
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success else { return nil }
    return result as? T
}

func frontWindow() -> String? {
    guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
    let element = AXUIElementCreateApplication(app.processIdentifier)
    guard let window: AXUIElement = value(element, kAXFocusedWindowAttribute) else { return nil }
    return value(window, kAXTitleAttribute)
}

func openWindows() -> [String] {
    let element = AXUIElementCreateApplication(windowsApp.processIdentifier)
    let windows: [AXUIElement] = value(element, kAXWindowsAttribute) ?? []
    return windows.compactMap { value($0, kAXTitleAttribute) }
}

// MARK: - Keys

let keyboard = CGEventSource(stateID: .hidSystemState)
let commandKey: CGKeyCode = 55
let optionKey: CGKeyCode = 58
let tabKey: CGKeyCode = 48
let deleteKey: CGKeyCode = 51
let returnKey: CGKeyCode = 36
/// On the U.S. layout, which the runners have.
let zKey: CGKeyCode = 6
let travKeys: [CGKeyCode] = [17, 15, 0, 9]

func post(_ key: CGKeyCode, isDown: Bool, _ flags: CGEventFlags) {
    guard let event = CGEvent(keyboardEventSource: keyboard, virtualKey: key, keyDown: isDown) else {
        stop("no key event")
    }
    event.flags = flags
    event.post(tap: .cghidEventTap)
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
}

func press(_ key: CGKeyCode, _ flags: CGEventFlags = []) {
    post(key, isDown: true, flags)
    post(key, isDown: false, flags)
}

/// The panel WindowHop draws, by its owner and its level above normal windows.
func isPanelShown() -> Bool {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.contains {
        $0[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier
            && ($0[kCGWindowLayer as String] as? Int ?? 0) >= Int(CGWindowLevelForKey(.popUpMenuWindow))
    }
}

/// Whether an event tap of `pid` is on: a slow runner needs a while to start the app.
func takesKeys(_ pid: pid_t) -> Bool {
    var count: UInt32 = 0
    CGGetEventTapList(0, nil, &count)
    var taps = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(count))
    CGGetEventTapList(count, &taps, &count)
    return taps.contains { $0.tappingProcess == pid && $0.enabled }
}

// MARK: - The run

guard AXIsProcessTrusted(), CGPreflightScreenCaptureAccess() else {
    stop("the shell has no Accessibility or no Screen Recording")
}
try? FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
let windowsApp = Process()
windowsApp.executableURL = Bundle.main.executableURL
windowsApp.arguments = ["--windows"]
do { try windowsApp.run() } catch { stop("the test windows did not start: \(error)") }
started.append(windowsApp)
waitUntil("two windows are open, \(second) in front") { frontWindow() == second && openWindows().count == 2 }

// a fresh runner has no settings; without the menu bar icon, Settings would open and come first
for (key, value) in [
    ("firstLaunchCompleted.v1", "true"), ("showMenuBarItem.v1", "true"), ("appearanceMode.v1", "windowPreviews"),
] {
    run("/usr/bin/defaults", ["write", domain, key, value == "true" ? "-bool" : "-string", value])
}
// WindowHop's own log, whose details macOS keeps only while someone reads them
let log = Process()
log.executableURL = URL(fileURLWithPath: "/usr/bin/log")
log.arguments = ["stream", "--level", "debug", "--style", "compact", "--predicate", "subsystem == \"\(domain)\""]
FileManager.default.createFile(atPath: file("windowhop.log"), contents: nil)
log.standardOutput = FileHandle(forWritingAtPath: file("windowhop.log"))
do { try log.run() } catch { stop("the log did not start: \(error)") }
started.append(log)
RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))

let app = Process()
app.executableURL = binary
do { try app.run() } catch { stop("WindowHop did not start: \(error)") }
started.append(app)
waitUntil("WindowHop takes the keys", seconds: 120) { takesKeys(app.processIdentifier) }

/// Waits, in short steps, for at most `seconds`; true when `condition` holds.
func holds(within seconds: Double, _ condition: () -> Bool) -> Bool {
    let end = Date(timeIntervalSinceNow: seconds)
    while !condition(), Date() < end { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1)) }
    return condition()
}
// it reads the windows after that, which takes seconds on a slow runner; until then it has none to show
waitUntil("Command-Tab shows the switcher", seconds: 120) {
    post(commandKey, isDown: true, .maskCommand)
    press(tabKey, .maskCommand)
    if holds(within: 5, isPanelShown) { return true }
    post(commandKey, isDown: false, [])
    return false
}
RunLoop.current.run(until: Date(timeIntervalSinceNow: 2))
picture("previews")
post(commandKey, isDown: false, [])
waitUntil("the release brings the other window forward") { frontWindow() == first }
waitUntil("the switcher is gone") { !isPanelShown() }

func openWithOptionTab() {
    post(optionKey, isDown: true, .maskAlternate)
    press(tabKey, .maskAlternate)
    post(optionKey, isDown: false, [])
    waitUntil("Option-Tab shows the switcher") { isPanelShown() }
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
}

openWithOptionTab()
press(tabKey)  // to the window in front, so only the search can choose the other one
for _ in 0..<2 { press(zKey) }
RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
picture("no-match")
for _ in 0..<2 { press(deleteKey) }
for key in travKeys { press(key) }
RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
picture("search")
press(returnKey)
waitUntil("typing a part of its title finds the other window") { frontWindow() == second }
waitUntil("the switcher is gone") { !isPanelShown() }

openWithOptionTab()
press(deleteKey)
func closeButton() -> AXUIElement? {
    let windows: [AXUIElement] = value(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) ?? []
    return windows.flatMap { value($0, kAXChildrenAttribute) as [AXUIElement]? ?? [] }
        .first { value($0, kAXTitleAttribute) == "Close Window" }
}
// On GitHub's Intel runner macOS's own icon service aborts right after each start, as Spotlight does
// there, and every NSAlert waits for it. Nothing in WindowHop can go on then, so only that is let pass.
if !holds(within: 20, { closeButton() != nil }), sample().contains("-[NSAlert init]"),
    sample().contains("-[ISIconManager _init]")
{
    print("not checked: the close question, because macOS gives no icon here and NSAlert waits for one")
    finish()
}
waitUntil("Delete asks before it closes", seconds: 60) { closeButton() != nil }
picture("close-question")
if let button = closeButton() { AXUIElementPerformAction(button, kAXPressAction as CFString) }
waitUntil("the window closes") { openWindows() == [second] }
finish()
