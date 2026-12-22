import AppKit
import WindowHopKit

/// What a person typed to find a window (#208), above the tiles. It only shows: the
/// panel never takes the keyboard, the event tap owns every key. So the caret is a
/// drawn line that does not blink, and no timer runs for it.
final class SwitcherSearchView: NSView {
    private let symbolView = NSImageView()
    private let textLabel = NSTextField(labelWithString: "")
    private let caretView = NSView()
    private let countLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = DesignTokens.searchFieldCornerRadius
        layer?.cornerCurve = .continuous

        symbolView.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: DesignTokens.searchSymbolSize, weight: .medium))
        symbolView.contentTintColor = .secondaryLabelColor
        addSubview(symbolView)

        // the end of a long text is what the person is typing
        textLabel.lineBreakMode = .byTruncatingHead
        textLabel.font = .systemFont(ofSize: DesignTokens.searchFontSize)
        textLabel.textColor = .labelColor
        addSubview(textLabel)

        caretView.wantsLayer = true
        caretView.layer?.cornerRadius = DesignTokens.searchCaretWidth / 2
        addSubview(caretView)

        countLabel.font = .monospacedDigitSystemFont(ofSize: DesignTokens.metadataFontSize, weight: .regular)
        countLabel.textColor = .secondaryLabelColor
        addSubview(countLabel)

        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(String(localized: "Search", comment: "Spoken name of the text typed in the switcher."))
        for view in [symbolView, textLabel, countLabel] { view.setAccessibilityElement(false) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func configure(_ search: ShownSearch, found: Int) {
        // a trailing space must move the caret too, and a label does not draw it
        textLabel.stringValue = search.text.replacingOccurrences(of: " ", with: "\u{00A0}")
        countLabel.stringValue = Self.countText(found: found, listed: search.listedCount)
        setAccessibilityValue(Self.spokenText(search, found: found))
        needsLayout = true
    }

    private static func countText(found: Int, listed: Int) -> String {
        // String(count): an interpolated integer follows the locale's digit grouping
        String(
            localized: "\(String(found)) of \(String(listed))",
            comment: "How many of the listed windows the typed text finds, such as 3 of 12.")
    }

    /// The typed text and what it found, for VoiceOver.
    static func spokenText(_ search: ShownSearch, found: Int) -> String {
        "\(search.text), \(found == 0 ? noMatches : countText(found: found, listed: search.listedCount))"
    }

    static var noMatches: String { String(localized: "No matches") }

    override func layout() {
        super.layout()
        let inset = DesignTokens.listRowHorizontalInset
        // the glass stands over the icons of List's rows
        symbolView.frame = NSRect(x: inset, y: 0, width: DesignTokens.listIconSize, height: bounds.height)
        let count = countLabel.cell?.cellSize ?? .zero
        countLabel.frame = NSRect(
            x: bounds.width - inset - ceil(count.width), y: ((bounds.height - ceil(count.height)) / 2).rounded(.down),
            width: ceil(count.width), height: ceil(count.height))
        let text = textLabel.cell?.cellSize ?? .zero
        let start = symbolView.frame.maxX + DesignTokens.listIconTitleGap
        let caret = DesignTokens.searchCaretGap + DesignTokens.searchCaretWidth
        let room = max(0, countLabel.frame.minX - DesignTokens.searchItemSpacing - caret - start)
        textLabel.frame = NSRect(
            x: start, y: ((bounds.height - ceil(text.height)) / 2).rounded(.down),
            width: min(ceil(text.width), room), height: ceil(text.height))
        // a cut text keeps its end at the caret
        textLabel.alignment = ceil(text.width) > room ? .right : .natural
        caretView.frame = NSRect(
            x: textLabel.frame.maxX + DesignTokens.searchCaretGap,
            y: ((bounds.height - DesignTokens.searchCaretHeight) / 2).rounded(.down),
            width: DesignTokens.searchCaretWidth, height: DesignTokens.searchCaretHeight)
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = DesignTokens.searchFieldFill.cgColor
        caretView.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
    }

    var textForTesting: String { textLabel.stringValue }
    var countForTesting: String { countLabel.stringValue }
}

/// Stands where the tiles were while nothing matches: what happened, and the two keys
/// that lead out of it.
final class SwitcherNoMatchView: NSView {
    private let titleLabel = NSTextField(labelWithString: SwitcherSearchView.noMatches)
    private let hintLabel = NSTextField(
        labelWithString: String(
            localized:
                "\(ShortcutFormatter.spokenKeyName(for: KeyCode.delete)) removes a letter, \(ShortcutFormatter.spokenKeyName(for: KeyCode.escape)) clears the search",
            comment: "Placeholders are the names of the Delete and the Escape keys."))

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        titleLabel.font = DesignTokens.titleFont
        titleLabel.textColor = .labelColor
        hintLabel.font = DesignTokens.metadataFont
        hintLabel.textColor = .secondaryLabelColor
        for label in [titleLabel, hintLabel] {
            label.alignment = .center
            addSubview(label)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        let title = ceil(titleLabel.cell?.cellSize.height ?? 0)
        let hint = ceil(hintLabel.cell?.cellSize.height ?? 0)
        let y = ((bounds.height - title - DesignTokens.searchMessageSpacing - hint) / 2).rounded(.down)
        hintLabel.frame = NSRect(x: 0, y: y, width: bounds.width, height: hint)
        titleLabel.frame = NSRect(
            x: 0, y: y + hint + DesignTokens.searchMessageSpacing, width: bounds.width, height: title)
    }
}
