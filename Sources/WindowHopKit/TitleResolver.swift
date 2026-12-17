import Foundation

/// Title fallback order, derived from AltTab's Window.bestEffortTitle:
/// 1. non-empty window title
/// 2. document name (last path component of the window's AXDocument)
/// 3. localized application name
public enum TitleResolver {
    public static func resolve(axTitle: String?, documentPath: String?, appName: String?) -> String {
        if let axTitle, !axTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return singleLine(axTitle)
        }
        if let documentName = documentName(fromPath: documentPath), !documentName.isEmpty {
            return documentName
        }
        return appName ?? ""
    }

    /// `title` with each line break as a space: some apps put the start of a message
    /// in the title, and its break took the tile's second line for nothing. A title
    /// with no break is returned as it is.
    static func singleLine(_ title: String) -> String {
        guard title.contains(where: \.isNewline) else { return title }
        return title.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func documentName(fromPath path: String?) -> String? {
        guard let path, !path.isEmpty else { return nil }
        let name = (path as NSString).lastPathComponent
        return name.removingPercentEncoding ?? name
    }
}
