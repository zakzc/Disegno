import Foundation

/// A starter diagram shown in the New Diagram sheet.
struct DiagramTemplate: Identifiable, Sendable {
    var id: String
    var title: String
    var file: DiagramFile
}

enum TemplateLibrary {
    /// The templates, in the order they are shown: (file id, title).
    private static let order: [(String, String)] = [
        ("flowchart", "Flowchart"), ("orgchart", "Org Chart"), ("er", "ER Diagram"),
        ("class", "Class Diagram"), ("mindmap", "Mind Map"), ("kanban", "Kanban"),
    ]

    /// The templates that ship with the app (`Resources/templates/template-*.drawio`, from draw.io, Apache 2.0).
    static func builtIn(in bundle: Bundle = .main) -> [DiagramTemplate] {
        order.compactMap { id, title in
            guard let url = bundle.url(forResource: "template-\(id)", withExtension: "drawio"),
                  let data = try? Data(contentsOf: url), var file = try? DrawioReader.read(data).file else { return nil }
            // New diagrams are infinite canvases (spec 3.2), whatever the original template used.
            for index in file.pages.indices { file.pages[index].extraAttributes["page"] = "0" }
            return DiagramTemplate(id: id, title: title, file: file)
        }
    }
}
