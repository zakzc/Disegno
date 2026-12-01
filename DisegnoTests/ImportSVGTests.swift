import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct ImportSVGTests {
    func store() throws -> DiagramStore {
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        return DiagramStore(context: ModelContext(container))
    }

    @Test func aDrawioSVGOpensEditable() throws {
        let outcome = try ImportService(store: try store()).importFile(data: SVGImportTests.drawioSVG(), fileName: "flow.svg")
        let file = try DrawioReader.read(Data(outcome.diagram.xml.utf8)).file
        #expect(file.pages[0].model.cells["a"] != nil && outcome.diagram.title == "flow")
    }

    @Test func aPlainSVGBecomesAnImage() throws {
        let outcome = try ImportService(store: try store()).importFile(data: Data(SVGImportTests.plain.utf8), fileName: "Logo.SVG")
        let file = try DrawioReader.read(Data(outcome.diagram.xml.utf8)).file
        #expect(file.pages[0].model.cells.values.contains { $0.style["shape"] == "image" })
    }

    @Test func brokenSVGAddsNothing() throws {
        let s = try store()
        #expect(throws: ImportError.self) { try ImportService(store: s).importFile(data: Data("<html/>".utf8), fileName: "x.svg") }
        #expect(try s.context.fetch(FetchDescriptor<Diagram>()).isEmpty)
    }
}

@MainActor
struct ImportPNGTests {
    func store() throws -> DiagramStore {
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        return DiagramStore(context: ModelContext(container))
    }

    @Test func aDrawioPNGOpensEditable() throws {
        let data = PNGImportTests.png([PNGImportTests.text("mxfile", PNGImportTests.mxfile)])
        let outcome = try ImportService(store: try store()).importFile(data: data, fileName: "flow.drawio.png")
        let file = try DrawioReader.read(Data(outcome.diagram.xml.utf8)).file
        #expect(file.pages[0].model.cells["a"] != nil)
        #expect(outcome.diagram.title == "flow")
    }

    @Test func aPlainPNGIsRefusedAndAddsNothing() throws {
        let s = try store()
        let data = PNGImportTests.png([])
        #expect(throws: ImportError.self) { try ImportService(store: s).importFile(data: data, fileName: "photo.png") }
        #expect(try s.context.fetch(FetchDescriptor<Diagram>()).isEmpty)
    }
}
