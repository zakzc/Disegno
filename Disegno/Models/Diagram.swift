import Foundation
import SwiftData

/// A diagram in the library, stored locally with SwiftData. It holds the whole `.drawio` file
/// (all pages) plus app data: title, dates, favorite, thumbnail and view state.
@Model
final class Diagram {
    var id: UUID = UUID()
    var title: String
    /// The full `.drawio` (`<mxfile>`) XML, uncompressed. Kept outside the main store file, so the
    /// gallery does not load every diagram.
    @Attribute(.externalStorage) var xmlData: Data
    /// All labels and page names as plain text, for gallery search.
    var labels: String = ""
    var createdAt: Date
    var modifiedAt: Date
    var isFavorite: Bool = false
    /// Set when the diagram moves to Recently Deleted; `nil` means active.
    var deletedAt: Date?

    /// View state, saved per diagram (not in the `.drawio` XML).
    var zoom: Double = 1
    var panX: Double = 0
    var panY: Double = 0
    var currentPageID: String?
    var canvasBackgroundRaw: String = CanvasBackground.light.rawValue
    var showsGrid: Bool = true

    @Attribute(.externalStorage) var thumbnail: Data?

    /// Where an imported diagram came from, for "Save Back to Original" (a security-scoped bookmark).
    var sourceBookmark: Data?
    var sourceFileName: String?

    /// The look new shapes and edges start with ("Set as Default Style"), as style strings.
    var defaultVertexStyle: String?
    var defaultEdgeStyle: String?

    /// Made through the Claude integration (spec 3.9). Only these diagrams are visible to Claude's tools.
    var createdByClaude: Bool = false

    init(title: String, xml: String, background: CanvasBackground = .light, now: Date = .now) {
        self.title = title
        self.xmlData = Data(xml.utf8)
        self.createdAt = now
        self.modifiedAt = now
        self.canvasBackgroundRaw = background.rawValue
    }

    var xml: String {
        get { String(decoding: xmlData, as: UTF8.self) }
        set { xmlData = Data(newValue.utf8) }
    }

    /// `true` while in Recently Deleted. (`isDeleted` is taken by SwiftData.)
    var isInTrash: Bool { deletedAt != nil }

    var canvasBackground: CanvasBackground {
        get { CanvasBackground(rawValue: canvasBackgroundRaw) ?? .light }
        set { canvasBackgroundRaw = newValue.rawValue }
    }

    var savedView: CanvasTransform {
        get { CanvasTransform(scale: CGFloat(zoom), offset: CGPoint(x: panX, y: panY)) }
        set {
            zoom = Double(newValue.scale)
            panX = Double(newValue.offset.x)
            panY = Double(newValue.offset.y)
        }
    }
}
