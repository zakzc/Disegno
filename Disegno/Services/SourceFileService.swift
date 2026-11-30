import Foundation

enum SourceFileError: LocalizedError, Equatable {
    case noSource
    case cannotResolve(fileName: String)
    case missing(fileName: String)
    case writeFailed(fileName: String, reason: String)

    var errorDescription: String? {
        switch self {
        case .noSource:
            "This diagram was not imported from a file, so there is no original to save back to."
        case .cannotResolve(let name):
            "Disegno can no longer find “\(name)”. Use Save as New Version instead."
        case .missing(let name):
            "“\(name)” is gone from its folder, so it was not recreated. Use Save as New Version instead."
        case .writeFailed(let name, let reason):
            "“\(name)” could not be written: \(reason)"
        }
    }
}

/// Writes a library diagram back to the file it was imported from, or to a new file.
/// The source is touched only by an explicit command, never during editing.
enum SourceFileService {
    static func hasSource(_ diagram: Diagram) -> Bool {
        diagram.sourceBookmark != nil
    }

    /// Overwrites the original file with the library copy. The caller confirms with the user first.
    /// A file that was moved or renamed is followed; one that was deleted is not recreated.
    static func saveBack(_ diagram: Diagram, compressed: Bool = false) throws {
        guard let bookmark = diagram.sourceBookmark else { throw SourceFileError.noSource }
        let name = diagram.sourceFileName ?? "the original file"

        var isStale = false
        let url: URL
        do {
            url = try URL(resolvingBookmarkData: bookmark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale)
        } catch {
            throw SourceFileError.cannotResolve(fileName: name)
        }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        guard FileManager.default.fileExists(atPath: url.path) else { throw SourceFileError.missing(fileName: name) }
        try write(try data(for: diagram, compressed: compressed), to: url, name: name)

        if isStale || url.lastPathComponent != name {
            // The file moved: remember where it is now.
            if let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
                diagram.sourceBookmark = fresh
            }
            diagram.sourceFileName = url.lastPathComponent
        }
    }

    /// Writes the library copy to a new file chosen by the user. The original is left alone.
    static func saveNewVersion(_ diagram: Diagram, to url: URL, compressed: Bool = false) throws {
        try write(try data(for: diagram, compressed: compressed), to: url, name: url.lastPathComponent)
    }

    /// `plan.drawio` → `plan v2.drawio`, `plan v2.drawio` → `plan v3.drawio`.
    static func newVersionName(for fileName: String?, title: String = "Diagram") -> String {
        guard let fileName, !fileName.isEmpty else { return "\(title).drawio" }
        let base = (fileName as NSString).deletingPathExtension
        if let range = base.range(of: #" v(\d+)$"#, options: .regularExpression),
           let number = Int(base[range].dropFirst(2)) {
            return "\(base[..<range.lowerBound]) v\(number + 1).drawio"
        }
        return "\(base) v2.drawio"
    }

    // MARK: Private

    private static func data(for diagram: Diagram, compressed: Bool) throws -> Data {
        guard compressed else { return diagram.xmlData }
        return try DrawioWriter.write(try DrawioReader.read(diagram.xmlData).file, compressed: true)
    }

    private static func write(_ data: Data, to url: URL, name: String) throws {
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw SourceFileError.writeFailed(fileName: name, reason: error.localizedDescription)
        }
    }
}
