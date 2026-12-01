import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct ShapeCatalogTests {
    let sections = ShapeCatalog.sections()
    var items: [LibraryItem] { sections.flatMap(\.items) }

    @Test func sectionsAreInTheExpectedOrder() {
        #expect(sections.map(\.title) == ["General", "Notes & Cards", "Flowchart", "Basic", "Arrows", "UML", "Entity Relation", "Misc"])
        #expect(sections.allSatisfy { !$0.items.isEmpty })
    }

    @Test func notesAndCardsHoldTheElevenPresets() {
        #expect(sections.first { $0.title == "Notes & Cards" }?.items.count == 11)
    }

    @Test func idsAreUnique() {
        #expect(Set(items.map(\.id)).count == items.count)
    }

    @Test func everyItemIsACleanDrawioSnippetWithContent() throws {
        for item in items {
            let result = try DrawioReader.read(Data(item.xml.utf8))
            #expect(result.warnings.isEmpty, "\(item.id): \(result.warnings)")
            let model = try #require(result.file.pages.first?.model)
            let bounds = model.topLevelBounds()
            #expect(bounds != nil && !(bounds?.isEmpty ?? true) || item.kind == .edge, "\(item.id)")
        }
    }

    @Test func everyShapeIsOneTheRendererKnows() throws {
        for item in items {
            let model = try #require(DrawioReader.read(Data(item.xml.utf8)).file.pages.first?.model)
            for cell in model.cells.values where cell.kind == .vertex {
                #expect(ShapeRegistry.geometry(for: cell.style, in: CGRect(x: 0, y: 0, width: 50, height: 50)).isKnown, "\(item.id): \(cell.style.serialized())")
            }
        }
    }

    @Test func everyItemHasAThumbnail() throws {
        for item in items {
            let file = try DrawioReader.read(Data(item.xml.utf8)).file
            #expect(ThumbnailService.png(for: file, palette: .light, fitting: CGSize(width: 96, height: 72)) != nil, "\(item.id)")
        }
    }

    @Test func searchMatchesTitlesAndKeywordsIgnoringCase() {
        #expect(ShapeCatalog.search("CIRCLE", in: sections).contains { $0.title == "Circle" })
        #expect(ShapeCatalog.search("box", in: sections).contains { $0.title == "Rectangle" })
        #expect(ShapeCatalog.search("post-it", in: sections).count >= 4)
        #expect(ShapeCatalog.search("  ", in: sections).count == items.count)
        #expect(ShapeCatalog.search("zzzzzz", in: sections).isEmpty)
    }

    @Test func theBasicShapesAreThere() {
        let titles = Set(items.map(\.title))
        for expected in ["Rectangle", "Rounded Rectangle", "Circle", "Ellipse", "Diamond", "Triangle", "Hexagon", "Cylinder", "Cloud", "Text", "Swimlane", "Container", "Class", "Interface", "Entity", "Terminator", "Decision", "Arrow"] {
            #expect(titles.contains(expected), "\(expected)")
        }
    }

    @Test func edgeItemsAreLooseEdges() throws {
        let edges = items.filter { $0.kind == .edge }
        #expect(edges.count >= 5)
        for item in edges {
            let model = try #require(DrawioReader.read(Data(item.xml.utf8)).file.pages.first?.model)
            let edge = try #require(model.cells.values.first { $0.kind == .edge })
            #expect(edge.source == nil && edge.target == nil)
            #expect(edge.geometry?.sourcePoint != nil && edge.geometry?.targetPoint != nil)
        }
    }

    @Test func onlyContainersLikeFramesAreInsertedBehind() {
        #expect(items.first { $0.title == "Frame" }?.insertsBehind == true)
        #expect(items.filter(\.insertsBehind).count == 1)
    }
}

struct PresetLibraryTests {
    @Test func theBuiltInPresetsLoadFromTheBundle() {
        let presets = PresetLibrary.builtIn()
        #expect(presets.count == 11)
        #expect(Set(presets.map(\.title)).count == 11)
        for title in ["Post-it Yellow", "Post-it Pink", "Post-it Blue", "Post-it Green", "Card", "Kanban Card", "Label", "Callout Box", "Banner", "Quote Box", "Frame"] {
            #expect(presets.contains { $0.title == title }, "\(title)")
        }
        #expect(presets.allSatisfy { $0.id.hasPrefix("preset-") })
    }

    @Test func thePostItsHaveFourDifferentColors() throws {
        let fills = try PresetLibrary.builtIn().filter { $0.title.hasPrefix("Post-it") }.map { item -> String in
            let model = try #require(DrawioReader.read(Data(item.xml.utf8)).file.pages.first?.model)
            return model.cells.values.first { $0.kind == .vertex }?.style["fillColor"] ?? ""
        }
        #expect(fills.count == 4 && Set(fills).count == 4 && !fills.contains(""))
    }

    @Test func theFrameIsADashedUnfilledContainer() throws {
        let frame = try #require(PresetLibrary.builtIn().first { $0.title == "Frame" })
        let model = try #require(DrawioReader.read(Data(frame.xml.utf8)).file.pages.first?.model)
        let style = try #require(model.cells.values.first { $0.kind == .vertex }?.style)
        #expect(style["container"] == "1" && style["dashed"] == "1" && style["fillColor"] == "none")
        #expect(frame.insertsBehind)
    }

    @Test func cardsAreGroupsOfSeveralCells() throws {
        for title in ["Card", "Kanban Card", "Quote Box"] {
            let item = try #require(PresetLibrary.builtIn().first { $0.title == title })
            let model = try #require(DrawioReader.read(Data(item.xml.utf8)).file.pages.first?.model)
            #expect(model.cells.values.filter { $0.kind == .vertex }.count >= 2, "\(title)")
        }
    }
}
