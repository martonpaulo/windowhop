import AppKit
import WindowHopKit
import WindowHopSupport

/// The dwell result shown entirely inside WindowHop. It presents the latest
/// snapshot at a larger size without touching application focus or window order.
final class ExpandedPreviewView: NSView {
    private let selectionPlate = NSView()
    private let surfaceView = NSView()
    private let imageView = NSImageView()
    private let badgeView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        selectionPlate.wantsLayer = true
        selectionPlate.layer?.cornerCurve = .continuous
        addSubview(selectionPlate)

        surfaceView.wantsLayer = true
        surfaceView.layer?.cornerCurve = .continuous
        addSubview(surfaceView)

        imageView.imageScaling = .scaleProportionallyDown
        imageView.wantsLayer = true
        imageView.layer?.cornerCurve = .continuous
        imageView.layer?.masksToBounds = true
        addSubview(imageView)

        badgeView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(badgeView)

        titleLabel.font = DesignTokens.titleFont
        titleLabel.textColor = .labelColor
        titleLabel.alignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail
        addSubview(titleLabel)

        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(String(localized: "Expanded window preview"))
        applyColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The badge settings, which `SwitcherPanel` sets from `Preferences` (#141).
    var badgeStyle = PreviewBadgeStyle() {
        didSet { if badgeStyle != oldValue { needsLayout = true } }
    }

    var badgeFrameForTesting: NSRect { badgeView.frame }

    /// The snapshot's own size, which the panel's canvas takes its shape from.
    var imageSize: CGSize? { imageView.image?.size }

    func configure(
        item: SwitcherItem, image: NSImage,
        titleTruncation: TitleTruncation = Preferences.Defaults.titleTruncation
    ) {
        imageView.image = image
        updateMetadata(item: item, titleTruncation: titleTruncation)
    }

    /// Drops the snapshot once the view is collapsed; `configure` always
    /// supplies a new one before the view is shown again.
    func releaseImage() {
        imageView.image = nil
    }

    /// Refreshes everything but the snapshot, so a metadata-only store refresh
    /// keeps the image that is already on screen.
    func updateMetadata(
        item: SwitcherItem, titleTruncation: TitleTruncation = Preferences.Defaults.titleTruncation
    ) {
        badgeView.image = item.icon
        // one line, so AppKit's own middle and head truncation apply here (#144)
        titleLabel.lineBreakMode = Self.lineBreakMode(for: titleTruncation)
        titleLabel.stringValue = item.displayTitle
        setAccessibilityValue(String(localized: "Expanded preview of \(item.displayTitle), \(item.appName)"))
        needsLayout = true
    }

    static func lineBreakMode(for truncation: TitleTruncation) -> NSLineBreakMode {
        switch truncation {
        case .end: return .byTruncatingTail
        case .middle: return .byTruncatingMiddle
        case .start: return .byTruncatingHead
        }
    }

    var titleLineBreakModeForTesting: NSLineBreakMode { titleLabel.lineBreakMode }

    override func layout() {
        super.layout()
        let titleHeight = DesignTokens.expandedPreviewTitleHeight
        let canvas = NSRect(
            x: DesignTokens.previewSelectionPadding,
            y: titleHeight + DesignTokens.previewSelectionPadding,
            width: bounds.width - DesignTokens.previewSelectionPadding * 2,
            height: bounds.height - titleHeight
                - DesignTokens.previewSelectionPadding * 2)
        selectionPlate.frame = canvas.insetBy(
            dx: -DesignTokens.previewSelectionPadding,
            dy: -DesignTokens.previewSelectionPadding)
        selectionPlate.layer?.cornerRadius =
            DesignTokens.expandedPreviewCornerRadius
            + DesignTokens.previewSelectionPadding
        surfaceView.frame = canvas
        surfaceView.layer?.cornerRadius = DesignTokens.expandedPreviewCornerRadius

        if let imageSize = imageView.image?.size,
            imageSize.width > 0, imageSize.height > 0
        {
            let scale = min(
                canvas.width / imageSize.width,
                canvas.height / imageSize.height)
            let fitted = NSSize(
                width: imageSize.width * scale,
                height: imageSize.height * scale)
            imageView.frame = NSRect(
                x: canvas.midX - fitted.width / 2,
                y: canvas.midY - fitted.height / 2,
                width: fitted.width, height: fitted.height)
        } else {
            imageView.frame = canvas
        }
        imageView.layer?.cornerRadius = DesignTokens.expandedPreviewCornerRadius

        badgeView.frame = PreviewBadgeLayout.frame(
            canvas: canvas, placement: badgeStyle.placement,
            side: PreviewBadgeLayout.expandedSide(size: badgeStyle.size),
            cornerOverlap: DesignTokens.expandedPreviewBadgeInset)
        titleLabel.frame = NSRect(
            x: 0, y: 0,
            width: bounds.width,
            height: titleHeight)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            selectionPlate.layer?.backgroundColor = DesignTokens.previewSelectionFill.cgColor
            surfaceView.layer?.backgroundColor = DesignTokens.previewSurfaceFill.cgColor
        }
    }
}
