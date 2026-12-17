import Foundation

/// Reads the order of windows on screen, so a session starts from what is really
/// in front (#198). Focus events alone miss two cases: the windows that were
/// already open at launch, and a focus change that a busy app never reported.
///
/// The window server lists windows front to back without saying which
/// Accessibility window each one is; `PreviewMatcher` pairs them, and a pair it
/// cannot tell apart is left out, so a guess never reorders the list.
public enum FrontOrder {
    /// One tracked window that can be on screen: no inactive tab, which shares
    /// its group's frame, and no minimized window.
    public struct Window<ID: Hashable> {
        public let id: ID
        public let pid: pid_t
        public let frame: CGRect?

        public init(id: ID, pid: pid_t, frame: CGRect?) {
            self.id = id
            self.pid = pid
            self.frame = frame
        }
    }

    public struct Reading<ID: Hashable>: Equatable {
        /// The paired windows, front to back.
        public let frontToBack: [ID]
        /// The window in front of every other, when it belongs to the active app and
        /// has a pair; nil otherwise. Right after a switch the two sources can
        /// disagree for a moment, and then neither decides.
        public let front: ID?
    }

    /// `onScreen` is the window server's list, front to back. Only ordinary
    /// windows count: a floating panel is in front without being in use.
    public static func read<ID: Hashable>(
        windows: [Window<ID>], onScreen: [PictureInPictureDetector.OnScreenWindow], activePID: pid_t?
    ) -> Reading<ID> {
        let ordinary = onScreen.filter { $0.layer == 0 }
        let pairs = PreviewMatcher.assign(
            requests: windows.map { PreviewMatcher.Request(id: $0.id, pid: $0.pid, title: "", frame: $0.frame) },
            candidates: ordinary.enumerated().map { index, window in
                PreviewMatcher.Candidate(index: index, pid: window.pid, title: "", frame: window.frame)
            })
        var idByPosition: [Int: ID] = [:]
        for window in windows {
            if let position = pairs[window.id] { idByPosition[position] = window.id }
        }
        let front = activePID != nil && ordinary.first?.pid == activePID ? idByPosition[0] : nil
        return Reading(
            frontToBack: ordinary.indices.compactMap { idByPosition[$0] },
            front: front)
    }
}
