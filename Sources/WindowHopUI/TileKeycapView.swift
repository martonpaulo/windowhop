import AppKit

/// The chord that selects a tile (#139), drawn as a small key cap in the
/// overlay colors Close uses, legible over any snapshot in Light and Dark. It
/// is decoration: the tile's accessibility help names the letter instead.
final class TileKeycapView: NSView {
    private let textField = NSTextField(labelWithString: "")

    var label: String? {
        didSet {
            textField.stringValue = label ?? ""
            isHidden = label == nil
        }
    }

    var isCompact = false {
        didSet { if isCompact != oldValue { applyFont() } }
    }

    private func applyFont() {
        textField.font = .systemFont(
            ofSize: isCompact ? DesignTokens.tileKeycapCompactFontSize : DesignTokens.tileKeycapFontSize,
            weight: DesignTokens.tileKeycapFontWeight)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = DesignTokens.tileKeycapCornerRadius
        layer?.cornerCurve = .continuous
        applyFont()
        textField.alignment = .center
        textField.textColor = DesignTokens.overlayGlyphColor
        addSubview(textField)
        setAccessibilityElement(false)
        textField.setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var fittingSize: NSSize {
        let text = textField.intrinsicContentSize
        let height = isCompact ? DesignTokens.tileKeycapCompactHeight : DesignTokens.tileKeycapHeight
        let padding =
            isCompact ? DesignTokens.tileKeycapCompactHorizontalPadding : DesignTokens.tileKeycapHorizontalPadding
        return NSSize(width: max(height, ceil(text.width) + padding * 2), height: height)
    }

    override func layout() {
        super.layout()
        let height = textField.intrinsicContentSize.height
        textField.frame = NSRect(
            x: 0, y: ((bounds.height - height) / 2).rounded(.down),
            width: bounds.width, height: height)
    }

    override func updateLayer() {
        layer?.backgroundColor = DesignTokens.overlayCircleColor.cgColor
    }

    override var wantsUpdateLayer: Bool { true }
}
