import AppKit
import WindowHopKit
import WindowHopSupport

extension WindowStore {
    /// Corrects the order from the windows really on screen, once at each
    /// session's start (#198): one public, permission-free window-server query,
    /// never made while idle.
    public func reconcileOrder() {
        let start = CFAbsoluteTimeGetCurrent()
        let candidates = windows.compactMap { window -> FrontOrder.Window<UUID>? in
            guard let pid = window.appProcessID, window.isActual, !window.isTabbed, !window.isMinimized else {
                return nil
            }
            return FrontOrder.Window(id: window.stableId, pid: pid, frame: window.frame)
        }
        guard !candidates.isEmpty else { return }
        let before = order.ids
        order.reconcile(
            with: FrontOrder.read(
                windows: candidates, onScreen: Self.onScreenWindowFacts(),
                activePID: NSWorkspace.shared.frontmostApplication?.processIdentifier))
        let elapsed = Duration.seconds(CFAbsoluteTimeGetCurrent() - start)
        Log.windows.debug(
            """
            order: read in \(elapsed, privacy: .public), \
            \(before == self.order.ids ? "unchanged" : "corrected", privacy: .public)
            """)
    }

    /// Every window on screen, front to back.
    package static func onScreenWindowFacts() -> [PictureInPictureDetector.OnScreenWindow] {
        guard
            let info = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements],
                kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        return info.compactMap { entry in
            guard let pid = entry[kCGWindowOwnerPID as String] as? Int,
                let layer = entry[kCGWindowLayer as String] as? Int,
                let bounds = entry[kCGWindowBounds as String] as? [String: CGFloat]
            else { return nil }
            return PictureInPictureDetector.OnScreenWindow(
                pid: pid_t(pid),
                frame: CGRect(
                    x: bounds["X"] ?? 0, y: bounds["Y"] ?? 0,
                    width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0),
                layer: layer)
        }
    }
}
