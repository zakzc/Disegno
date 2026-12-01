import SwiftData
import Foundation

enum ImportError: LocalizedError, Equatable {
    case unsupportedType(fileName: String)
    case tooLarge(fileName: String, limitMB: Int)
    case invalid(fileName: String, reason: String)

    var errorDescription: String? {
        switch self {
        case .unsupportedType(let name):
            "“\(name)” was not imported: only .drawio, .xml, .svg and .drawio.png files can be opened."
        case .tooLarge(let name, let limit):
            "“\(name)” was not imported: it is larger than \(limit) MB."
        case .invalid(let name, let reason):
            "“\(name)” was not imported: \(reason)"
        }
    }
}

struct ImportOutcome {
    var diagram: Diagram
    /// What was skipped or repaired while loading; empty for a clean file.
    var warnings: [String]
}

/// Adds a **copy** of a `.drawio` / `.xml` file to the library. The source file is never touched,
/// and a file that fails to load adds nothing.
@MainActor
struct ImportService {
    static let defaultMaxBytes = 100 * 1024 * 1024

    let store: DiagramStore
    var maxBytes = ImportService.defaultMaxBytes

    @discardableResult
    func importFile(
        data: Data, fileName: String, bookmark: Data? = nil, background: CanvasBackground = .light
    ) throws -> ImportOutcome {
        let name = fileName as NSString
        let kind = name.pathExtension.lowercased()
        guard ["drawio", "xml", "svg", "png"].contains(kind) else {
            throw ImportError.unsupportedType(fileName: fileName)
        }
        guard data.count <= maxBytes else {
            throw ImportError.tooLarge(fileName: fileName, limitMB: maxBytes / (1024 * 1024))
        }

        // Everything that can fail happens before the library is touched.
        let result: DrawioReadResult
        do {
            if kind == "png" {
                guard let content = PNGImport.drawioContent(in: data) else { throw DrawioError.notDrawio }
                result = try DrawioReader.read(content)
            } else if kind == "svg" {
                if let content = SVGImport.drawioContent(in: data) {
                    result = try DrawioReader.read(content)
                } else if let file = SVGImport.imageFile(from: data, title: name.deletingPathExtension) {
                    result = DrawioReadResult(file: file, warnings: [])
                } else {
                    throw DrawioError.notDrawio
                }
            } else {
                result = try DrawioReader.read(data)
            }
        } catch {
            throw ImportError.invalid(fileName: fileName, reason: Self.reason(for: error))
        }

        let diagram = try store.create(title: Self.title(of: fileName), file: result.file, background: background)
        diagram.sourceFileName = fileName
        diagram.sourceBookmark = bookmark
        try store.context.save()
        return ImportOutcome(diagram: diagram, warnings: result.warnings)
    }

    /// The file name without its extensions (`a.drawio.png` → `a`).
    private static func title(of fileName: String) -> String {
        var title = (fileName as NSString).deletingPathExtension
        if kind(of: title) == "drawio" { title = (title as NSString).deletingPathExtension }
        return title
    }

    private static func kind(of name: String) -> String { (name as NSString).pathExtension.lowercased() }

    private static func reason(for error: Error) -> String {
        switch error {
        case DrawioError.emptyFile: "the file is empty."
        case DrawioError.invalidXML: "it is not valid XML."
        case DrawioError.notDrawio: "it is not a draw.io diagram."
        case DrawioError.noPages: "it has no pages that could be read."
        default: "it could not be read."
        }
    }
}
