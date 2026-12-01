import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct AppSettingsTests {
    private func defaults() -> UserDefaults {
        let suite = "disegno.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func freshDefaultsMatchTheSpec() {
        let s = AppSettings.load(from: defaults())
        #expect(s.defaultPalette == nil)                // follow the Mac
        #expect(s.showsGrid && s.gridSize == 10 && !s.pageView)
        #expect(s.defaultFont == "Helvetica")
        #expect(s.snapsToGrid && s.snapsToGuides && s.connectionArrows)
        #expect(s.exportFormat == .png && s.exportScale == 1 && !s.exportTransparent && s.exportBorder == 10 && !s.exportCompressed)
    }

    @Test func savedValuesComeBack() {
        let d = defaults()
        var s = AppSettings()
        s.defaultPalette = .sepia; s.showsGrid = false; s.gridSize = 20; s.pageView = true; s.defaultFont = "Avenir"
        s.snapsToGrid = false; s.snapsToGuides = false; s.connectionArrows = false
        s.exportFormat = .pdf; s.exportScale = 3; s.exportTransparent = true; s.exportBorder = 40; s.exportCompressed = true
        s.save(to: d)
        #expect(AppSettings.load(from: d) == s)
    }

    @Test func nonsenseStoredValuesFallBackOrClamp() {
        let d = defaults()
        d.set("magenta", forKey: "settings.defaultPalette")
        d.set(-5, forKey: "settings.gridSize")
        d.set("pdq", forKey: "settings.exportFormat")
        d.set(99, forKey: "settings.exportScale")
        d.set(-1, forKey: "settings.exportBorder")
        d.set("  ", forKey: "settings.defaultFont")
        let s = AppSettings.load(from: d)
        #expect(s.defaultPalette == nil && s.exportFormat == .png)
        #expect(s.gridSize == AppSettings.gridSizeRange.lowerBound)
        #expect(s.exportScale == ExportOptions.scaleRange.upperBound && s.exportBorder == 0)
        #expect(s.defaultFont == "Helvetica")
    }

    @Test func exportDefaultsFillTheExportOptions() {
        var s = AppSettings()
        s.exportFormat = .svg; s.exportScale = 2; s.exportTransparent = true; s.exportBorder = 0; s.exportCompressed = true
        let o = s.exportOptions
        #expect(o.format == .svg && o.scale == 2 && o.transparent && o.border == 0 && o.compressed && !o.selectionOnly)
    }

    @Test func aNewBlankFileFollowsTheGridAndPageSettings() {
        var s = AppSettings()
        s.gridSize = 25; s.pageView = true; s.showsGrid = false
        let page = DiagramFile.blank(settings: s).pages[0]
        #expect(page.extraAttributes["gridSize"] == "25" && page.extraAttributes["page"] == "1" && page.extraAttributes["grid"] == "0")
        let plain = DiagramFile.blank().pages[0]
        #expect(plain.extraAttributes["gridSize"] == "10" && plain.extraAttributes["page"] == "0" && plain.extraAttributes["grid"] == "1")
    }

    @Test func aNewDiagramGetsTheDefaultFontAndGrid() throws {
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let store = DiagramStore(context: ModelContext(container))
        var s = AppSettings()
        s.defaultFont = "Avenir"; s.showsGrid = false; s.defaultPalette = .solarized
        let diagram = try store.createBlank(settings: s, systemPalette: .dark)
        #expect(diagram.defaultVertexStyle == "fontFamily=Avenir;" && diagram.defaultEdgeStyle == "fontFamily=Avenir;")
        #expect(!diagram.showsGrid && diagram.canvasBackground == .solarized)

        let followed = try store.createBlank(settings: AppSettings(), systemPalette: .dark)
        #expect(followed.canvasBackground == .dark && followed.defaultVertexStyle == nil)
    }

    @Test func settingsReachTheController() throws {
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let store = DiagramStore(context: ModelContext(container))
        let session = try DiagramSession(diagram: try store.create(), store: store, debounce: .seconds(60))
        let controller = CanvasController(session: session, palette: .light)
        var s = AppSettings()
        s.snapsToGrid = false; s.snapsToGuides = false; s.connectionArrows = false
        controller.apply(s)
        #expect(!controller.snapsToGrid && !controller.snapsToGuides && !controller.showsConnectionArrows)
    }
}
