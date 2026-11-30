import Foundation
import Testing
@testable import Disegno

@MainActor
struct SourceFileServiceTests {
    /// A diagram with a source file in a fresh temporary folder.
    private func makeDiagram(content: String = "original") throws -> (Diagram, URL, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("disegno-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("source.drawio")
        try Data(content.utf8).write(to: url)
        let file = DiagramFile.blank(pageName: "Edited")
        let xml = String(decoding: try DrawioWriter.write(file, compressed: false), as: UTF8.self)
        let diagram = Diagram(title: "Source", xml: xml)
        diagram.sourceFileName = "source.drawio"
        diagram.sourceBookmark = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        return (diagram, url, folder)
    }

    @Test func saveBackOverwritesTheSourceWithTheLibraryCopy() throws {
        let (diagram, url, _) = try makeDiagram()
        try SourceFileService.saveBack(diagram)
        let written = try Data(contentsOf: url)
        #expect(try DrawioReader.read(written).file.pages[0].name == "Edited")
    }

    @Test func saveBackCanWriteCompressedPages() throws {
        let (diagram, url, _) = try makeDiagram()
        try SourceFileService.saveBack(diagram, compressed: true)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains(#"compressed="true""#) && !text.contains("<mxCell"))
        #expect(try DrawioReader.read(Data(text.utf8)).file.pages[0].name == "Edited")
    }

    @Test func aDiagramWithoutASourceCannotSaveBack() throws {
        let diagram = Diagram(title: "No source", xml: "<mxfile/>")
        #expect(!SourceFileService.hasSource(diagram))
        #expect(throws: SourceFileError.noSource) { try SourceFileService.saveBack(diagram) }
    }

    @Test func aMissingSourceIsNotRecreated() throws {
        let (diagram, url, _) = try makeDiagram()
        try FileManager.default.removeItem(at: url)
        #expect(throws: SourceFileError.self) { try SourceFileService.saveBack(diagram) }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func aMovedSourceIsFoundAndTheBookmarkRefreshed() throws {
        let (diagram, url, folder) = try makeDiagram()
        let moved = folder.appendingPathComponent("renamed.drawio")
        try FileManager.default.moveItem(at: url, to: moved)
        try SourceFileService.saveBack(diagram)
        #expect(try DrawioReader.read(Data(contentsOf: moved)).file.pages[0].name == "Edited")
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func aBrokenBookmarkGivesAClearError() throws {
        let diagram = Diagram(title: "Bad", xml: "<mxfile/>")
        diagram.sourceBookmark = Data([1, 2, 3])
        diagram.sourceFileName = "x.drawio"
        #expect(throws: SourceFileError.self) { try SourceFileService.saveBack(diagram) }
    }

    @Test func saveAsNewVersionWritesANewFileAndLeavesTheSourceAlone() throws {
        let (diagram, url, folder) = try makeDiagram(content: "keep me")
        let newURL = folder.appendingPathComponent("source v2.drawio")
        try SourceFileService.saveNewVersion(diagram, to: newURL)
        #expect(try DrawioReader.read(Data(contentsOf: newURL)).file.pages[0].name == "Edited")
        #expect(try String(contentsOf: url, encoding: .utf8) == "keep me")
    }

    @Test func suggestedNewVersionNameAddsAVersionNumber() {
        #expect(SourceFileService.newVersionName(for: "plan.drawio") == "plan v2.drawio")
        #expect(SourceFileService.newVersionName(for: "plan v2.drawio") == "plan v3.drawio")
        #expect(SourceFileService.newVersionName(for: nil, title: "My diagram") == "My diagram.drawio")
    }
}
