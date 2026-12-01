import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct ImportServiceTests {
    private func make() throws -> (ImportService, DiagramStore) {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Diagram.self, configurations: configuration)
        let store = DiagramStore(context: ModelContext(container))
        return (ImportService(store: store), store)
    }

    private func count(_ store: DiagramStore) throws -> Int {
        try store.context.fetchCount(FetchDescriptor<Diagram>())
    }

    let sample = Data(DrawioReaderTests.twoPages.utf8)

    @Test func importAddsACopyToTheLibrary() throws {
        let (service, store) = try make()
        let outcome = try service.importFile(data: sample, fileName: "My Flow.drawio")
        #expect(outcome.diagram.title == "My Flow")
        #expect(try count(store) == 1)
        let stored = try DrawioReader.read(Data(outcome.diagram.xml.utf8)).file
        #expect(stored.pages.map(\.name) == ["Page-1", "Second"])
        #expect(outcome.diagram.labels.contains("Start"))
        #expect(outcome.diagram.currentPageID == "p1")
    }

    @Test func importRemembersTheSourceFile() throws {
        let (service, _) = try make()
        let bookmark = Data([1, 2, 3])
        let outcome = try service.importFile(data: sample, fileName: "a.drawio", bookmark: bookmark)
        #expect(outcome.diagram.sourceFileName == "a.drawio")
        #expect(outcome.diagram.sourceBookmark == bookmark)
    }

    @Test func compressedFilesAreStoredUncompressed() throws {
        let (service, _) = try make()
        let packed = try DrawioCompression.compress(DrawioCompressionTests.sampleXML)
        let data = Data(#"<mxfile compressed="true"><diagram id="c" name="C">\#(packed)</diagram></mxfile>"#.utf8)
        let outcome = try service.importFile(data: data, fileName: "c.drawio")
        #expect(outcome.diagram.xml.contains("<mxCell"))
        #expect(outcome.diagram.xml.contains(#"compressed="false""#))
    }

    @Test func titleDropsTheFileExtensions() throws {
        let (service, _) = try make()
        for (name, title) in [("a.drawio", "a"), ("b.xml", "b"), ("Plan v2.DRAWIO", "Plan v2"), ("noext.xml", "noext")] {
            #expect(try service.importFile(data: sample, fileName: name).diagram.title == title)
        }
    }

    @Test func loadWarningsAreReported() throws {
        let (service, _) = try make()
        let data = Data(#"<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="e" edge="1" parent="1" source="nope"/></root></mxGraphModel>"#.utf8)
        let outcome = try service.importFile(data: data, fileName: "w.drawio")
        #expect(!outcome.warnings.isEmpty)
    }

    @Test func aFailedImportAddsNothingAndSaysWhy() throws {
        let (service, store) = try make()
        let bad: [(Data, String)] = [
            (Data(), "empty.drawio"),
            (Data("not xml <".utf8), "broken.drawio"),
            (Data("<html/>".utf8), "page.xml"),
            (Data("<html/>".utf8), "image.svg"),   // SVG files are accepted now, but only real SVG
            (sample, "notes.txt"),
            (sample, "noextension"),
        ]
        for (data, name) in bad {
            do {
                _ = try service.importFile(data: data, fileName: name)
                Issue.record("\(name) should have failed")
            } catch let error as ImportError {
                #expect(error.errorDescription?.contains(name) == true, "\(error.errorDescription ?? "")")
            }
        }
        #expect(try count(store) == 0)
    }

    @Test func hugeFilesAreRefusedBeforeParsing() throws {
        let (service, store) = try make()
        #expect(throws: ImportError.self) {
            try ImportService(store: store, maxBytes: 100).importFile(data: sample, fileName: "big.drawio")
        }
        #expect(try count(store) == 0)
        _ = service
    }

    @Test func importingTheSameFileTwiceMakesTwoCopies() throws {
        let (service, store) = try make()
        _ = try service.importFile(data: sample, fileName: "a.drawio")
        _ = try service.importFile(data: sample, fileName: "a.drawio")
        #expect(try count(store) == 2)
    }
}
