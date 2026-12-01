import CoreGraphics
import Foundation
import SwiftData
import Testing
@testable import Disegno

struct TemplateLibraryTests {
    @Test func sixTemplatesShipWithTheApp() {
        let templates = TemplateLibrary.builtIn()
        #expect(templates.map(\.title) == ["Flowchart", "Org Chart", "ER Diagram", "Class Diagram", "Mind Map", "Kanban"])
        #expect(Set(templates.map(\.id)).count == 6)
    }

    @Test func everyTemplateHasContentAndAThumbnail() {
        for template in TemplateLibrary.builtIn() {
            let page = template.file.pages[0]
            #expect(page.model.cells.count > 3, "\(template.title)")
            let renderer = DiagramRenderer(page: page, palette: .light)
            #expect(!renderer.contentBounds().isEmpty, "\(template.title)")
            #expect(ThumbnailService.png(for: template.file, palette: .light, fitting: ThumbnailService.cardSize) != nil, "\(template.title)")
        }
    }

    @Test func templatesAreNewInfiniteCanvasDiagrams() {
        for template in TemplateLibrary.builtIn() {
            #expect(template.file.pages[0].extraAttributes["page"] != "1", "\(template.title)")
        }
    }

    @MainActor
    @Test func aTemplateBecomesANewDiagramInTheLibrary() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let store = DiagramStore(context: ModelContext(try ModelContainer(for: Diagram.self, configurations: configuration)))
        let template = try #require(TemplateLibrary.builtIn().first { $0.title == "Flowchart" })
        let diagram = try store.create(title: template.title, file: template.file, background: .dark)
        #expect(diagram.title == "Flowchart" && diagram.canvasBackground == .dark)
        #expect(diagram.thumbnail != nil && !diagram.labels.isEmpty)
        #expect(try DrawioReader.read(diagram.xmlData).file.pages.count == template.file.pages.count)
        // The template itself is untouched: a second diagram gets its own copy.
        let again = try store.create(title: "Again", file: template.file)
        #expect(again.id != diagram.id)
    }
}
