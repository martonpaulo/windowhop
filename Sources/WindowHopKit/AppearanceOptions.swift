import Foundation

/// The bounds of one user-chosen dimension in points: a closed range and a step.
/// Settings › Appearance offers only bounded options (#142); each has its
/// default in `Preferences.Defaults` and its bounds here, so the slider, the
/// stored value and the panel all agree on one rule.
public struct PointSetting: Sendable, Equatable {
    public let range: ClosedRange<Double>
    public let step: Double

    public init(range: ClosedRange<Double>, step: Double) {
        self.range = range
        self.step = step
    }

    /// The nearest in-range multiple of `step`, counted from the lower bound.
    /// A non-finite value (a damaged store) takes `fallback`, the default.
    public func clamped(_ value: Double, fallback: Double) -> Double {
        guard value.isFinite else { return fallback }
        let bounded = min(max(value, range.lowerBound), range.upperBound)
        let steps = ((bounded - range.lowerBound) / step).rounded()
        return min(range.lowerBound + steps * step, range.upperBound)
    }

    /// A stored property-list value read as a length: a finite number, never a
    /// Boolean, which `as? Double` would read as 0 or 1.
    public static func storedLength(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber,
            // a Boolean's type encoding is a C char, which no stored length has
            String(cString: number.objCType) != "c",
            number.doubleValue.isFinite
        else { return nil }
        return number.doubleValue
    }

    /// The panel's outer inset around the tile grid, equal on all four sides.
    public static let panelPadding = PointSetting(range: 8...40, step: 1)

    /// The Window Previews canvas width; its height follows the fixed 16:10
    /// shape (#140).
    public static let thumbnailWidth = PointSetting(range: 128...360, step: 1)

    /// The App Icons icon. 48 pt still leaves a two-line title zone of
    /// readable width; text and controls never scale with it (#145).
    public static let iconSize = PointSetting(range: 48...128, step: 1)

    /// The Window Previews app badge at the default thumbnail width; other
    /// widths scale it (`PreviewBadgeLayout`, #141). The upper bound is also
    /// the badge's largest drawn size.
    public static let previewBadgeSize = PointSetting(range: 32...64, step: 1)
}

/// Where the app badge sits on a Window Previews canvas (#141). Bottom right
/// is today's corner anchor. Stored as the raw value, never an index.
public enum PreviewBadgePlacement: String, CaseIterable, Identifiable, Sendable {
    case bottomRight
    case center

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bottomRight: return String(localized: "Bottom right")
        case .center: return String(localized: "Center")
        }
    }
}

/// The two badge settings a tile and the expanded preview draw from (#141).
public struct PreviewBadgeStyle: Equatable, Sendable {
    public var placement: PreviewBadgePlacement
    /// Points at the default thumbnail width.
    public var size: Double

    public init(
        placement: PreviewBadgePlacement = Preferences.Defaults.previewBadgePlacement,
        size: Double = Preferences.Defaults.previewBadgeSize
    ) {
        self.placement = placement
        self.size = size
    }
}

/// The one rule for the app badge's size and frame, shared by the tile and the
/// expanded preview so they never drift (#141).
public enum PreviewBadgeLayout {
    /// The expanded badge at the default size, today's 56 pt.
    static let expandedSideAtDefault = 56.0
    static let expandedScale = expandedSideAtDefault / Preferences.Defaults.previewBadgeSize

    /// A tile's badge side: `size` at the default thumbnail width, in
    /// proportion to `canvasWidth`, never above the setting's upper bound
    /// (owner, D3 A: 48 pt at 188 pt, about 33 pt at 128 pt, at most 64 pt).
    public static func tileSide(size: Double, canvasWidth: Double) -> CGFloat {
        let scaled = size * canvasWidth / Preferences.Defaults.thumbnailWidth
        return CGFloat(min(scaled, PointSetting.previewBadgeSize.range.upperBound).rounded())
    }

    /// The expanded preview's badge side. Its canvas is not a thumbnail, so
    /// only the setting scales it.
    public static func expandedSide(size: Double) -> CGFloat {
        CGFloat((size * expandedScale).rounded())
    }

    /// Bottom right overhangs the canvas corner by `cornerOverlap`; Center
    /// sits on the canvas's midpoint, where no overlap applies.
    public static func frame(
        canvas: CGRect, placement: PreviewBadgePlacement, side: CGFloat, cornerOverlap: CGFloat
    ) -> CGRect {
        switch placement {
        case .bottomRight:
            return CGRect(
                x: canvas.maxX - side + cornerOverlap, y: canvas.minY - cornerOverlap,
                width: side, height: side)
        case .center:
            return CGRect(
                x: canvas.midX - side / 2, y: canvas.midY - side / 2, width: side, height: side)
        }
    }
}

/// Where a long window title gives way when it does not fit (#144). End is
/// today's rendering; Middle and Start keep the end of the title, where an
/// editor's project, a browser profile or the #92 folder qualifier sits.
/// Stored as the raw value, never an index, so a reorder needs no migration.
public enum TitleTruncation: String, CaseIterable, Identifiable, Sendable {
    case end
    case middle
    case start

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .end: return String(localized: "End")
        case .middle: return String(localized: "Middle")
        case .start: return String(localized: "Start")
        }
    }
}

/// How a Window Previews tile draws its snapshot in the 16:10 canvas (#146).
/// Fill covers the canvas and crops the overflow (#127); Fit shows the whole
/// window, centred, with the preview surface in the unused bands (#13, #33).
/// Stored as the raw value, never an index.
public enum PreviewScaling: String, CaseIterable, Identifiable, Sendable {
    case fill
    case fit

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fill: return String(localized: "Fill")
        case .fit: return String(localized: "Fit")
        }
    }
}

/// Shortens a title in the middle or at the start so it fits a frame the
/// caller measures (#144). AppKit's own middle and head truncation work on one
/// line only, and the switcher tile keeps two, so the string itself is cut.
public enum TitleElision {
    public static let ellipsis = "…"

    /// `title` when it fits or `truncation` is End, else the longest cut found
    /// by a binary search on the kept characters that `fits` accepts. Word wrap
    /// is not strictly monotonic, so the result may keep a character or two
    /// less than the true maximum; it always fits, or is the bare ellipsis.
    ///
    /// With `fitsFirstLine`, Middle keeps the head that fills the first line and
    /// then the longest tail after the ellipsis, so the ellipsis sits at the line
    /// break and the second line shows the end, where windows of one app differ;
    /// an even split left a few letters on each side of it (#144 audit).
    public static func fit(
        _ title: String, truncation: TitleTruncation, fits: (String) -> Bool,
        fitsFirstLine: ((String) -> Bool)? = nil
    ) -> String {
        guard truncation != .end, !fits(title) else { return title }
        let characters = Array(title)
        if truncation == .middle, let fitsFirstLine,
            let lineFilled = headThenTail(characters, fits: fits, fitsFirstLine: fitsFirstLine)
        {
            return lineFilled
        }
        return longest(upTo: characters.count - 1, fallback: ellipsis) { kept in
            let candidate = cut(characters, keeping: kept, truncation: truncation)
            return fits(candidate) ? candidate : nil
        }
    }

    /// `title` with each space-separated word that the text system would split
    /// inside a line cut with the ellipsis instead (#180). Word wrap splits a
    /// word wider than its line at any character, so a narrow tile showed
    /// «Downloa / ds». A word keeps the line-break opportunities the text system
    /// has inside it, such as after a `/` in a path: `lastBreak(word, count)`
    /// answers the last one within the first `count` characters, or nil. Only
    /// where none fits is the word cut to the longest prefix that fits one line
    /// with the ellipsis, and the rest of that word dropped.
    public static func cuttingOverlongWords(
        _ title: String, fitsLine: (String) -> Bool, lastBreak: (String, Int) -> Int?
    ) -> String {
        title.split(separator: " ", omittingEmptySubsequences: false)
            .map { cuttingForcedSplit(String($0), fitsLine: fitsLine, lastBreak: lastBreak) }
            .joined(separator: " ")
    }

    private static func cuttingForcedSplit(
        _ word: String, fitsLine: (String) -> Bool, lastBreak: (String, Int) -> Int?
    ) -> String {
        var kept = ""
        var rest = Array(word)
        while !rest.isEmpty, !fitsLine(String(rest)) {
            let line = longest(upTo: rest.count - 1, fallback: "") { count in
                let candidate = String(rest.prefix(count))
                return fitsLine(candidate) ? candidate : nil
            }.count
            if let breakAt = lastBreak(String(rest), line), breakAt > 0, breakAt < rest.count {
                kept += String(rest.prefix(breakAt))
                rest = Array(rest.dropFirst(breakAt))
                continue
            }
            let cut = longest(upTo: line, fallback: ellipsis) { count in
                let candidate = String(rest.prefix(count)) + ellipsis
                return fitsLine(candidate) ? candidate : nil
            }
            return kept + cut
        }
        return kept + String(rest)
    }

    /// The head that fits one line, then the longest tail; nil when no tail fits.
    private static func headThenTail(
        _ characters: [Character], fits: (String) -> Bool, fitsFirstLine: (String) -> Bool
    ) -> String? {
        let head = longest(upTo: characters.count - 1, fallback: "") { count in
            let candidate = String(characters.prefix(count)).trimmingCharacters(in: .whitespaces)
            return fitsFirstLine(candidate) ? candidate : nil
        }
        guard !head.isEmpty else { return nil }
        let available = characters.count - head.count - 1
        let result = longest(upTo: available, fallback: "") { count in
            guard count > 0 else { return nil }
            let tail = String(characters.suffix(count)).trimmingCharacters(in: .whitespaces)
            let candidate = head + ellipsis + tail
            return fits(candidate) ? candidate : nil
        }
        return result.isEmpty ? nil : result
    }

    /// The candidate of the largest count in 0...upper that `make` accepts, by
    /// binary search, else `fallback`.
    private static func longest(upTo upper: Int, fallback: String, _ make: (Int) -> String?) -> String {
        var best = fallback
        var low = 0
        var high = upper
        while low <= high {
            let count = (low + high) / 2
            if let candidate = make(count) {
                best = candidate
                low = count + 1
            } else {
                high = count - 1
            }
        }
        return best
    }

    /// `kept` characters of `characters` around one ellipsis, with no space
    /// next to it.
    static func cut(_ characters: [Character], keeping kept: Int, truncation: TitleTruncation)
        -> String
    {
        let trailingCount: Int
        switch truncation {
        case .end: trailingCount = 0
        case .middle: trailingCount = kept / 2
        case .start: trailingCount = kept
        }
        let leading = String(characters.prefix(kept - trailingCount))
            .trimmingCharacters(in: .whitespaces)
        let trailing = String(characters.suffix(trailingCount))
            .trimmingCharacters(in: .whitespaces)
        return leading + ellipsis + trailing
    }

    /// Ends the title at a word that is already cut when nothing after it fits:
    /// AppKit would add its own ellipsis to that word's, as in "Manage……".
    public static func endingAtACutWord(_ title: String, fits: (String) -> Bool) -> String {
        guard !fits(title) else { return title }
        let words = title.split(separator: " ", omittingEmptySubsequences: false)
        for index in words.indices.dropLast() where words[index].hasSuffix(ellipsis) {
            let start = words[...index].joined(separator: " ")
            let next = words[index + 1].prefix(1) + ellipsis
            if fits(start), !fits("\(start) \(next)") { return start }
        }
        return title
    }
}
