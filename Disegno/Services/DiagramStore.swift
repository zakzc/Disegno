import Foundation
import SwiftData

/// All changes to the library go through here. There is no limit on the number of diagrams.
@MainActor
struct DiagramStore {
    /// How long a deleted diagram stays in Recently Deleted.
    static let trashRetention: TimeInterval = 30 * 24 * 60 * 60

    let context: ModelContext

    /// The number of active (not deleted) diagrams.
    var activeCount: Int {
        let descriptor = FetchDescriptor<Diagram>(predicate: #Predicate { $0.deletedAt == nil })
        return (try? context.fetchCount(descriptor)) ?? 0
    }

    // MARK: Creating

    @discardableResult
    func create(
        title: String = "Untitled", file: DiagramFile = .blank(), background: CanvasBackground = .light, now: Date = .now
    ) throws -> Diagram {
        let xml = String(decoding: try DrawioWriter.write(file, compressed: false), as: UTF8.self)
        let diagram = Diagram(title: title, xml: xml, background: background, now: now)
        diagram.labels = file.searchableText()
        diagram.currentPageID = file.pages.first?.id
        diagram.thumbnail = ThumbnailService.png(for: file, palette: background, fitting: ThumbnailService.cardSize)
        context.insert(diagram)
        try context.save()
        return diagram
    }

    @discardableResult
    func duplicate(_ diagram: Diagram, now: Date = .now) throws -> Diagram {
        let copy = Diagram(title: "\(diagram.title) copy", xml: diagram.xml, background: diagram.canvasBackground, now: now)
        copy.labels = diagram.labels
        copy.showsGrid = diagram.showsGrid
        copy.thumbnail = diagram.thumbnail
        copy.currentPageID = diagram.currentPageID
        context.insert(copy)
        try context.save()
        return copy
    }

    // MARK: Editing

    /// Writes an edited file back to its library item (the autosave path).
    func update(_ diagram: Diagram, file: DiagramFile, now: Date = .now) throws {
        diagram.xml = String(decoding: try DrawioWriter.write(file, compressed: false), as: UTF8.self)
        diagram.labels = file.searchableText()
        diagram.modifiedAt = now
        try context.save()
    }

    func rename(_ diagram: Diagram, to title: String) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        diagram.title = trimmed
        diagram.modifiedAt = .now
        try context.save()
    }

    func toggleFavorite(_ diagram: Diagram) throws {
        diagram.isFavorite.toggle()
        try context.save()
    }

    // MARK: Deleting and restoring

    func moveToTrash(_ diagram: Diagram, now: Date = .now) throws {
        diagram.deletedAt = now
        try context.save()
    }

    func restore(_ diagram: Diagram) throws {
        diagram.deletedAt = nil
        try context.save()
    }

    func deletePermanently(_ diagram: Diagram) throws {
        context.delete(diagram)
        try context.save()
    }

    func emptyTrash() throws {
        try context.delete(model: Diagram.self, where: #Predicate { $0.deletedAt != nil })
        try context.save()
    }

    /// Removes diagrams that have been in Recently Deleted longer than the retention period (called at launch).
    func purgeExpired(now: Date = .now) throws {
        let cutoff = now.addingTimeInterval(-Self.trashRetention)
        try context.delete(model: Diagram.self, where: #Predicate {
            if let deletedAt = $0.deletedAt { deletedAt < cutoff } else { false }
        })
        try context.save()
    }
}

/// Filtering, searching and sorting of the gallery, on plain arrays so it is easy to test.
enum DiagramLibrary {
    enum Section: Sendable { case all, favorites, recentlyDeleted }
    enum Sort: Sendable { case modified, created, name }

    /// `ascending == nil` uses the natural direction: newest first for dates, A–Z for names.
    static func items(
        _ diagrams: [Diagram], section: Section, search: String = "", sort: Sort = .modified, ascending: Bool? = nil
    ) -> [Diagram] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = diagrams.filter { diagram in
            switch section {
            case .all: if diagram.isInTrash { return false }
            case .favorites: if diagram.isInTrash || !diagram.isFavorite { return false }
            case .recentlyDeleted: if !diagram.isInTrash { return false }
            }
            guard !query.isEmpty else { return true }
            return diagram.title.localizedCaseInsensitiveContains(query) || diagram.labels.localizedCaseInsensitiveContains(query)
        }
        let direction = ascending ?? (sort == .name)
        return filtered.sorted { first, second in
            let before: Bool
            switch sort {
            case .modified: before = first.modifiedAt < second.modifiedAt
            case .created: before = first.createdAt < second.createdAt
            case .name: before = first.title.localizedStandardCompare(second.title) == .orderedAscending
            }
            return direction ? before : !before
        }
    }
}
