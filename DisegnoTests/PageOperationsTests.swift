import CoreGraphics
import Foundation
import Testing
@testable import Disegno

struct PageOperationsTests {
    func file(_ names: [String]) -> DiagramFile {
        var result = DiagramFile.blank(pageName: names[0])
        result.pages[0].id = "p0"
        for (index, name) in names.dropFirst().enumerated() {
            var page = DiagramFile.blank(pageName: name).pages[0]
            page.id = "p\(index + 1)"
            result.pages.append(page)
        }
        return result
    }

    @Test func addPageAppendsABlankPageWithTheNextName() {
        var f = file(["Page-1"])
        let id = f.addPage()
        #expect(f.pages.count == 2)
        #expect(f.pages[1].id == id && f.pages[1].name == "Page-2")
        #expect(f.pages[1].model.cells["1"]?.kind == .layer)
    }

    @Test func newPageNamesNeverClash() {
        var f = file(["Page-1", "Page-3"])
        f.addPage()
        #expect(f.pages.map(\.name) == ["Page-1", "Page-3", "Page-4"])
        #expect(Set(f.pages.map(\.id)).count == 3)
    }

    @Test func renameTrimsAndRejectsEmptyNames() {
        var f = file(["A", "B"])
        let renamed = f.renamePage("p1", to: "  Renamed ")
        let empty = f.renamePage("p1", to: "   ")
        let missing = f.renamePage("missing", to: "X")
        #expect(renamed && !empty && !missing)
        #expect(f.pages[1].name == "Renamed")
    }

    @Test func duplicateCopiesTheContentRightAfterTheOriginal() throws {
        var f = file(["A", "B"])
        f.pages[0].model.cells["x"] = Cell(id: "x", parent: "1", value: .text("hi"), kind: .vertex, geometry: Geometry(width: 5, height: 5))
        f.pages[0].model.childOrder["1"] = ["x"]
        let duplicated = f.duplicatePage("p0")
        let copyID = try #require(duplicated)
        #expect(f.pages.map(\.name) == ["A", "A copy", "B"])
        #expect(f.pages[1].id == copyID && copyID != "p0")
        #expect(f.pages[1].model == f.pages[0].model)
        let missing = f.duplicatePage("missing")
        #expect(missing == nil)
    }

    @Test func deleteRemovesAPageButNeverTheLastOne() {
        var f = file(["A", "B"])
        let first = f.deletePage("p0")
        #expect(first && f.pages.map(\.id) == ["p1"])
        let last = f.deletePage("p1")
        let missing = f.deletePage("missing")
        #expect(!last && !missing && f.pages.count == 1)
    }

    @Test func movePageReorders() {
        var f = file(["A", "B", "C"])
        let toEnd = f.movePage("p0", to: 2)
        #expect(toEnd && f.pages.map(\.name) == ["B", "C", "A"])
        let toStart = f.movePage("p0", to: 0)
        #expect(toStart && f.pages.map(\.name) == ["A", "B", "C"])
        let outOfRange = f.movePage("p0", to: 9)
        let missing = f.movePage("missing", to: 0)
        #expect(!outOfRange && !missing)
    }

    @Test func pageNeighbourAfterDeleteIsTheNextOtherwiseThePrevious() {
        let f = file(["A", "B", "C"])
        #expect(f.pageID(afterRemoving: "p1") == "p2")
        #expect(f.pageID(afterRemoving: "p2") == "p1")
        #expect(f.pageID(afterRemoving: "p0") == "p1")
    }
}

struct PageViewTests {
    func page(_ attributes: [String: String]) -> DiagramPage {
        var page = DiagramFile.blank().pages[0]
        page.extraAttributes = attributes
        return page
    }

    @Test func infinitePagesHaveNoPageRect() {
        #expect(page(["page": "0"]).pageRect == nil)
        #expect(page([:]).pageRect == nil)
    }

    @Test func pageViewUsesThePageSizeAndScale() {
        #expect(page(["page": "1", "pageWidth": "827", "pageHeight": "1169"]).pageRect == CGRect(x: 0, y: 0, width: 827, height: 1169))
        #expect(page(["page": "1", "pageWidth": "100", "pageHeight": "50", "pageScale": "2"]).pageRect == CGRect(x: 0, y: 0, width: 200, height: 100))
    }

    @Test func missingOrBadSizesFallBackToA4() {
        #expect(page(["page": "1"]).pageRect == CGRect(x: 0, y: 0, width: 827, height: 1169))
        #expect(page(["page": "1", "pageWidth": "abc", "pageHeight": "-5"]).pageRect == CGRect(x: 0, y: 0, width: 827, height: 1169))
    }
}
