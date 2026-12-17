import AppKit
import WindowHopKit
import WindowHopSupport

/// A tile's geometry and the content it renders, kept beside the view so
/// the view file holds its drawing and layout only.
extension SwitcherTileView {
    package struct Metrics {
        package let tileSize: NSSize
        let contentHeight: CGFloat  // icon or preview area height
        /// The App Icons icon's side; Window Previews draws no icon there.
        var iconSize: CGFloat = 0
        /// The panel's gaps between tiles and rows, and how far Close reaches
        /// past the first tiles' leading and top edges (#147: List rows sit
        /// in one column, close together, with Close inside the row).
        var columnSpacing: CGFloat = DesignTokens.tileSpacing
        var rowSpacing: CGFloat = DesignTokens.tileRowSpacing
        var closeOverflow: (leading: CGFloat, top: CGFloat) = (
            DesignTokens.closeButtonLeadingOverflow, DesignTokens.closeButtonTopOverflow
        )

        /// One List row at its preferred width (#147). The panel may cap the
        /// width on a narrow display; the height never changes, because the
        /// tab count sits on the title's line.
        static var list: Metrics {
            Metrics(
                tileSize: NSSize(width: SwitcherTileView.listPreferredRowWidth, height: DesignTokens.listRowHeight),
                contentHeight: DesignTokens.listIconSize,
                iconSize: DesignTokens.listIconSize,
                columnSpacing: 0,
                rowSpacing: DesignTokens.listRowSpacing,
                closeOverflow: (0, 0))
        }

        /// `iconSize` is `Preferences.iconSize` (#145).
        static func appIcons(
            iconSize: CGFloat = CGFloat(Preferences.Defaults.iconSize), showTabCounts: Bool
        ) -> Metrics {
            let contentHeight = DesignTokens.appIconsContentHeight(iconSize: iconSize)
            return Metrics(
                tileSize: NSSize(
                    width: DesignTokens.appIconsTileWidth(iconSize: iconSize),
                    height: DesignTokens.tileHeight(
                        contentHeight: contentHeight, showMetadata: showTabCounts)),
                contentHeight: contentHeight,
                iconSize: iconSize)
        }

        /// Preview containers share one fixed canvas shape, so every card is
        /// identical; any window covers it (#127). `canvasWidth` is
        /// `Preferences.thumbnailWidth` (#140).
        static func windowPreviews(canvasWidth: CGFloat, showTabCounts: Bool) -> Metrics {
            let contentHeight = DesignTokens.previewContentHeight(width: canvasWidth)
            return Metrics(
                tileSize: NSSize(
                    width: canvasWidth + DesignTokens.tileLabelInset * 2,
                    height: DesignTokens.tileHeight(
                        contentHeight: contentHeight,
                        showMetadata: showTabCounts)),
                contentHeight: contentHeight)
        }

        /// App Icons ignores `canvasWidth`, Window Previews `iconSize`, and
        /// List both.
        static func metrics(
            for mode: AppearanceMode,
            showTabCounts: Bool,
            canvasWidth: CGFloat,
            iconSize: CGFloat = CGFloat(Preferences.Defaults.iconSize)
        ) -> Metrics {
            switch mode {
            case .appIcons: .appIcons(iconSize: iconSize, showTabCounts: showTabCounts)
            case .windowPreviews: .windowPreviews(canvasWidth: canvasWidth, showTabCounts: showTabCounts)
            case .list: .list
            }
        }

        /// The metrics `preferences` asks for now. The controller's shared
        /// multi-display limits and each panel's own grid read this one place,
        /// so they never size tiles differently (#145).
        @MainActor
        package static func current(_ preferences: Preferences, mode: AppearanceMode? = nil) -> Metrics {
            metrics(
                for: mode ?? preferences.appearanceMode,
                showTabCounts: preferences.showTabCounts,
                canvasWidth: CGFloat(preferences.thumbnailWidth),
                iconSize: CGFloat(preferences.iconSize))
        }
    }

    /// Everything `configure` renders from its arguments. The panel compares
    /// it to skip tiles whose data did not change (TileReusePlan, #119); the
    /// preview image is not part of it, because deliveries reach the tile
    /// directly by window id.
    struct Content: Equatable {
        let displayTitle: String
        let appName: String
        let icon: NSImage?
        let tabCount: Int?
        let mode: AppearanceMode
        let showTabCounts: Bool
        /// Part of the content so a width change reconfigures a pooled tile
        /// instead of keeping its old metrics (#140).
        let canvasWidth: CGFloat
        /// Part of the content so an icon-size change reconfigures a pooled
        /// tile instead of keeping its old metrics (#145).
        let iconSize: CGFloat
        /// Part of the content so a setting change reconfigures a pooled tile (#144).
        let titleTruncation: TitleTruncation
        /// Part of the content so a scaling change reconfigures a pooled tile (#146).
        let previewScaling: PreviewScaling
        /// Part of the content so a badge change reconfigures a pooled tile (#141).
        let badgeStyle: PreviewBadgeStyle
        let shortcutLabel: String?
        /// Part of the content so a pooled tile gains or loses its Close control (#192).
        let isClosable: Bool

        init(
            item: SwitcherItem, mode: AppearanceMode, showTabCounts: Bool, canvasWidth: CGFloat,
            iconSize: CGFloat = CGFloat(Preferences.Defaults.iconSize),
            titleTruncation: TitleTruncation = Preferences.Defaults.titleTruncation,
            previewScaling: PreviewScaling = Preferences.Defaults.previewScaling,
            badgeStyle: PreviewBadgeStyle = PreviewBadgeStyle()
        ) {
            shortcutLabel = item.shortcut?.label
            isClosable = item.isClosable
            displayTitle = item.displayTitle
            appName = item.appName
            icon = item.icon
            tabCount = item.tabCount
            self.mode = mode
            self.showTabCounts = showTabCounts
            self.canvasWidth = canvasWidth
            self.iconSize = iconSize
            self.titleTruncation = titleTruncation
            self.previewScaling = previewScaling
            self.badgeStyle = badgeStyle
        }

        static func == (lhs: Content, rhs: Content) -> Bool {
            // an app's icon is one cached instance, so identity is the cheap,
            // exact test; comparing image data would cost more than a redraw
            lhs.displayTitle == rhs.displayTitle && lhs.appName == rhs.appName
                && lhs.icon === rhs.icon && lhs.tabCount == rhs.tabCount
                && lhs.mode == rhs.mode && lhs.showTabCounts == rhs.showTabCounts
                && lhs.canvasWidth == rhs.canvasWidth && lhs.iconSize == rhs.iconSize
                && lhs.titleTruncation == rhs.titleTruncation
                && lhs.previewScaling == rhs.previewScaling && lhs.badgeStyle == rhs.badgeStyle
                && lhs.shortcutLabel == rhs.shortcutLabel && lhs.isClosable == rhs.isClosable
        }
    }

    /// The preferred List row width: AltTab's readable width, the reference
    /// text measured once in the title font, plus the row's fixed chrome
    /// (#147). The fonts are fixed tokens, so one measurement is exact.
    nonisolated static let listPreferredRowWidth: CGFloat = {
        let text = NSAttributedString(
            string: DesignTokens.listReadableReferenceText,
            attributes: [
                .font: NSFont.systemFont(ofSize: DesignTokens.titleFontSize, weight: DesignTokens.titleFontWeight),
                .kern: DesignTokens.titleLetterSpacing,
            ])
        return ceil(text.size().width) + DesignTokens.listRowHorizontalInset * 2
            + DesignTokens.listIconSize + DesignTokens.listIconTitleGap
            + DesignTokens.listTitleAccessoryGap + DesignTokens.listKeycapSlotWidth
    }()
}
