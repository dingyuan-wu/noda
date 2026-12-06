import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

/// Synchronizes local `.noda` boards with macOS native Spotlight (`⌘Space`) via `CoreSpotlight`.
public enum SpotlightIndexer {
    public static let domainIdentifier = "app.noda.mac.boards"

    public static func indexBoard(
        document: BoardDocument,
        url: URL,
        folderPath: String,
        thumbnailData: Data? = nil
    ) {
        guard CSSearchableIndex.isIndexingAvailable() else { return }

        let attrs = CSSearchableItemAttributeSet(contentType: .content)
        attrs.title = document.title
        attrs.displayName = document.title
        attrs.contentModificationDate = document.updatedAt

        var snippets: [String] = []
        var keywords: Set<String> = ["诺达画板", "Noda", document.title]
        if !folderPath.isEmpty {
            snippets.append("文件夹：\(folderPath)")
            keywords.insert(folderPath)
        }

        for page in document.pages {
            keywords.insert(page.name)
            for el in page.elements {
                if !el.text.isEmpty {
                    snippets.append(el.text.replacingOccurrences(of: "\n", with: " "))
                }
                if !el.notes.isEmpty {
                    snippets.append(el.notes.replacingOccurrences(of: "\n", with: " "))
                }
                if let table = el.tableData {
                    snippets.append(table.allSearchableText())
                }
                for tag in el.tags { keywords.insert(tag) }
                if let role = el.semanticRole {
                    keywords.insert(role.chineseName)
                    keywords.insert(role.rawValue)
                }
            }
        }

        let description = snippets.joined(separator: " · ")
        attrs.contentDescription = String(description.prefix(800))
        attrs.keywords = Array(keywords.prefix(60))
        attrs.thumbnailData = thumbnailData

        let item = CSSearchableItem(
            uniqueIdentifier: url.standardizedFileURL.path,
            domainIdentifier: domainIdentifier,
            attributeSet: attrs
        )

        CSSearchableIndex.default().indexSearchableItems([item]) { _ in }
    }

    public static func removeBoard(at url: URL) {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: [url.standardizedFileURL.path]) { _ in }
    }

    public static func boardURL(from userActivity: NSUserActivity) -> URL? {
        guard userActivity.activityType == CSSearchableItemActionType,
              let path = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String else {
            return nil
        }
        let url = URL(fileURLWithPath: path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
