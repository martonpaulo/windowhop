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
        DispatchQueue.main.asyncAfter(deadline: .now() + probeDiscoveryTime) {
            guard let window = store.windows.first(where: { $0.appProcessID == pid && $0.title == title }) else {
                writeLine("probe-activation: no window \"\(title)\" of process \(pid)")
                exit(1)
            }
            if stopsTheApp { kill(pid, SIGSTOP) }
            let start = ContinuousClock.now
            WindowActions.activate(window)
            Timer.scheduledTimer(withTimeInterval: probeInterval, repeats: true) { _ in
                MainActor.assumeIsolated {
                    let elapsed = ContinuousClock.now - start
                    let isInFront = WindowStore.onScreenWindowFacts().first { $0.layer == 0 }?.pid == pid
                    guard isInFront || elapsed > .seconds(probeTimeLimit) else { return }
                    if stopsTheApp { kill(pid, SIGCONT) }
                    writeLine(isInFront ? "IN_FRONT \(elapsed / .milliseconds(1)) ms" : "NOT_IN_FRONT")
                    exit(isInFront ? 0 : 1)
                }
            }
        }
        NSApplication.shared.run()
    }
}
