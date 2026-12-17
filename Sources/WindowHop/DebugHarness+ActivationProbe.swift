import AppKit
import WindowHopAccessibility

/// `--probe-activation <pid> <title> [--stop]`: switches to one window exactly as
/// a session does and prints how long its app took to come in front (#196). With
/// `--stop` the app is stopped by `SIGSTOP` first, so it answers nothing, and is
/// continued at the end. It brings that app forward, so it needs the real screen;
/// use it only with a disposable app.
extension DebugHarness {
    private static let probeDiscoveryTime: TimeInterval = 2
    private static let probeInterval: TimeInterval = 0.005
    private static let probeTimeLimit: TimeInterval = 5

    static func runActivationProbe(pid: pid_t, title: String, stopsTheApp: Bool) {
        let store = startDiscovery(for: "probe-activation")
        // as the real app: macOS can refuse an activation asked by a process that can never be active
        NSApplication.shared.setActivationPolicy(.accessory)
        DispatchQueue.main.asyncAfter(deadline: .now() + probeDiscoveryTime) {
            let known = store.windows.filter { $0.appProcessID == pid }
            guard let window = known.first(where: { $0.title == title }) else {
                writeLine("probe-activation: no window \"\(title)\" of process \(pid); it has \(known.map(\.title))")
                exit(1)
            }
            writeLine("BEFORE \(frontState()), target window known: yes")
            if stopsTheApp { kill(pid, SIGSTOP) }
            let start = ContinuousClock.now
            WindowActions.activate(window)
            Timer.scheduledTimer(withTimeInterval: probeInterval, repeats: true) { _ in
                MainActor.assumeIsolated {
                    let elapsed = ContinuousClock.now - start
                    let isInFront = WindowStore.onScreenWindowFacts().first { $0.layer == 0 }?.pid == pid
                    guard isInFront || elapsed > .seconds(probeTimeLimit) else { return }
                    if stopsTheApp { kill(pid, SIGCONT) }
                    writeLine("AFTER \(frontState())")
                    writeLine(isInFront ? "IN_FRONT \(elapsed / .milliseconds(1)) ms" : "NOT_IN_FRONT")
                    exit(isInFront ? 0 : 1)
                }
            }
        }
        NSApplication.shared.run()
    }

    /// The process of the first ordinary window, and the app macOS calls frontmost.
    private static func frontState() -> String {
        let window = WindowStore.onScreenWindowFacts().first { $0.layer == 0 }?.pid
        let app = NSWorkspace.shared.frontmostApplication?.processIdentifier
        return
            "front window: \(window.map { String($0) } ?? "none"), frontmost app: \(app.map { String($0) } ?? "none")"
    }
}
