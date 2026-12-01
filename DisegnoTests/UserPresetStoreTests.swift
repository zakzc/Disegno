import Foundation
import Testing
@testable import Disegno

struct UserPresetStoreTests {
    func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("disegno-presets-\(UUID().uuidString)", isDirectory: true)
    }

    let snippet = """
    <mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
    <mxCell id="a" value="Hello" style="rounded=1;fillColor=#ffeeaa;" vertex="1" parent="1"><mxGeometry x="40" y="40" width="120" height="60" as="geometry"/></mxCell>
    </root></mxGraphModel>
    """

    @Test func aSavedPresetIsListedWithItsNameAndKeepsItsShapes() throws {
        let store = UserPresetStore(directory: directory())
        let saved = try store.save(name: "My note", xml: snippet)
        let listed = store.presets()
        #expect(listed.map(\.title) == ["My note"] && listed.first?.id == saved.id)
        let file = try DrawioReader.read(Data(try #require(listed.first).xml.utf8)).file
        #expect(file.pages.first?.model.cells["a"]?.style["fillColor"] == "#ffeeaa")
    }

    @Test func presetsSurviveARestart() throws {
        let folder = directory()
        _ = try UserPresetStore(directory: folder).save(name: "Kept", xml: snippet)
        #expect(UserPresetStore(directory: folder).presets().map(\.title) == ["Kept"])
    }

    @Test func twoPresetsWithTheSameNameDoNotOverwriteEachOther() throws {
        let store = UserPresetStore(directory: directory())
        let first = try store.save(name: "Same", xml: snippet)
        let second = try store.save(name: "Same", xml: snippet)
        #expect(first.id != second.id && store.presets().count == 2)
    }

    @Test func renamingChangesTheTitleOnly() throws {
        let store = UserPresetStore(directory: directory())
        let saved = try store.save(name: "Old", xml: snippet)
        try store.rename(saved.id, to: "New")
        #expect(store.presets().map(\.title) == ["New"] && store.presets().first?.id == saved.id)
    }

    @Test func deletingRemovesTheFile() throws {
        let store = UserPresetStore(directory: directory())
        let saved = try store.save(name: "Gone", xml: snippet)
        try store.delete(saved.id)
        #expect(store.presets().isEmpty)
    }

    @Test func namesAreCleanedAndEmptyOnesRefused() throws {
        let store = UserPresetStore(directory: directory())
        #expect(throws: UserPresetStore.StoreError.self) { try store.save(name: "   ", xml: snippet) }
        let saved = try store.save(name: "../../etc/passwd", xml: snippet)
        #expect(!saved.id.contains("/") && !saved.id.contains(".."))
        #expect(store.presets().count == 1)
    }

    @Test func unreadableXMLIsRefused() throws {
        let store = UserPresetStore(directory: directory())
        #expect(throws: UserPresetStore.StoreError.self) { try store.save(name: "Bad", xml: "not xml") }
    }

    @Test func idsOnlyReachFilesInsideTheFolder() throws {
        let store = UserPresetStore(directory: directory())
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("outside-\(UUID().uuidString).drawio")
        try Data("x".utf8).write(to: outside)
        try? store.delete("../" + outside.deletingPathExtension().lastPathComponent)
        #expect(FileManager.default.fileExists(atPath: outside.path))
    }

    @Test func theSidebarShowsMyPresetsFirstWhenThereAreAny() throws {
        let store = UserPresetStore(directory: directory())
        #expect(ShapeCatalog.sections(userPresets: []).first?.title == "General")
        let saved = try store.save(name: "Mine", xml: snippet)
        let sections = ShapeCatalog.sections(userPresets: store.presets())
        #expect(sections.first?.title == "My Presets" && sections.first?.items.first?.id == saved.id)
        #expect(sections.first?.items.first?.kind == .preset)
    }
}
