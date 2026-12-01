import CoreGraphics
import SwiftData
import Foundation

/// The preferences in the Settings window (spec 6.4), kept in `UserDefaults`.
/// Every value read back is checked, so a damaged preference falls back to its default.
struct AppSettings: Equatable, Sendable {
    static let gridSizeRange = 2...100
    static let fallbackFont = "Helvetica"

    // General
    /// `nil` follows the Mac's appearance.
    var defaultPalette: CanvasBackground?
    var showsGrid = true
    var gridSize = 10
    var pageView = false
    var defaultFont = AppSettings.fallbackFont
    // Editing
    var snapsToGrid = true
    var snapsToGuides = true
    var connectionArrows = true
    // Export
    var exportFormat = ExportOptions.Format.png
    var exportScale: CGFloat = 1
    var exportTransparent = false
    var exportBorder: CGFloat = 10
    var exportCompressed = false

    private enum Key {
        static let palette = "settings.defaultPalette", grid = "settings.showsGrid", gridSize = "settings.gridSize"
        static let pageView = "settings.pageView", font = "settings.defaultFont"
        static let snapGrid = "settings.snapsToGrid", snapGuides = "settings.snapsToGuides", arrows = "settings.connectionArrows"
        static let format = "settings.exportFormat", scale = "settings.exportScale", transparent = "settings.exportTransparent"
        static let border = "settings.exportBorder", compressed = "settings.exportCompressed"
    }

    static func load(from defaults: UserDefaults = .standard) -> AppSettings {
        var s = AppSettings()
        func bool(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? fallback }
        func number(_ key: String, _ fallback: Double) -> Double { (defaults.object(forKey: key) as? NSNumber)?.doubleValue ?? fallback }
        s.defaultPalette = defaults.string(forKey: Key.palette).flatMap(CanvasBackground.init(rawValue:))
        s.showsGrid = bool(Key.grid, s.showsGrid)
        s.gridSize = min(max(Int(number(Key.gridSize, 10)), gridSizeRange.lowerBound), gridSizeRange.upperBound)
        s.pageView = bool(Key.pageView, s.pageView)
        let font = defaults.string(forKey: Key.font)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        s.defaultFont = font.isEmpty ? fallbackFont : font
        s.snapsToGrid = bool(Key.snapGrid, s.snapsToGrid)
        s.snapsToGuides = bool(Key.snapGuides, s.snapsToGuides)
        s.connectionArrows = bool(Key.arrows, s.connectionArrows)
        s.exportFormat = defaults.string(forKey: Key.format).flatMap { name in ExportOptions.Format.allCases.first { $0.fileExtension == name } } ?? .png
        s.exportScale = min(max(CGFloat(number(Key.scale, 1)), ExportOptions.scaleRange.lowerBound), ExportOptions.scaleRange.upperBound)
        s.exportTransparent = bool(Key.transparent, s.exportTransparent)
        s.exportBorder = min(max(CGFloat(number(Key.border, 10)), ExportOptions.borderRange.lowerBound), ExportOptions.borderRange.upperBound)
        s.exportCompressed = bool(Key.compressed, s.exportCompressed)
        return s
    }

    func save(to defaults: UserDefaults = .standard) {
        if let defaultPalette { defaults.set(defaultPalette.rawValue, forKey: Key.palette) } else { defaults.removeObject(forKey: Key.palette) }
        defaults.set(showsGrid, forKey: Key.grid)
        defaults.set(gridSize, forKey: Key.gridSize)
        defaults.set(pageView, forKey: Key.pageView)
        defaults.set(defaultFont, forKey: Key.font)
        defaults.set(snapsToGrid, forKey: Key.snapGrid)
        defaults.set(snapsToGuides, forKey: Key.snapGuides)
        defaults.set(connectionArrows, forKey: Key.arrows)
        defaults.set(exportFormat.fileExtension, forKey: Key.format)
        defaults.set(Double(exportScale), forKey: Key.scale)
        defaults.set(exportTransparent, forKey: Key.transparent)
        defaults.set(Double(exportBorder), forKey: Key.border)
        defaults.set(exportCompressed, forKey: Key.compressed)
    }

    /// The Export sheet's starting choices.
    var exportOptions: ExportOptions {
        var options = ExportOptions(format: exportFormat)
        options.scale = exportScale
        options.transparent = exportTransparent
        options.border = exportBorder
        options.compressed = exportCompressed
        return options
    }
}

extension DiagramFile {
    /// A new blank diagram with the grid and page settings applied.
    static func blank(settings: AppSettings) -> DiagramFile {
        var file = blank()
        file.pages[0].extraAttributes["gridSize"] = String(settings.gridSize)
        file.pages[0].extraAttributes["grid"] = settings.showsGrid ? "1" : "0"
        file.pages[0].extraAttributes["page"] = settings.pageView ? "1" : "0"
        return file
    }
}

extension DiagramStore {
    /// A new blank diagram that follows the settings; `systemPalette` is used when they say to follow the Mac.
    @discardableResult
    func createBlank(settings: AppSettings, systemPalette: CanvasBackground) throws -> Diagram {
        let diagram = try create(file: .blank(settings: settings), background: settings.defaultPalette ?? systemPalette)
        diagram.showsGrid = settings.showsGrid
        if settings.defaultFont != AppSettings.fallbackFont, !settings.defaultFont.contains(where: { ";=".contains($0) }) {
            diagram.defaultVertexStyle = "fontFamily=\(settings.defaultFont);"
            diagram.defaultEdgeStyle = "fontFamily=\(settings.defaultFont);"
        }
        try context.save()
        return diagram
    }
}
