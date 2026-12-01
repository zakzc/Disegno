import AppKit
import SwiftUI

/// The Settings window (⌘,): General, Editing and Export defaults.
struct SettingsView: View {
    @State private var settings = AppSettings.load()
    private let fonts = NSFontManager.shared.availableFontFamilies

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { general }
            Tab("Editing", systemImage: "pencil.and.ruler") { editing }
            Tab("Export", systemImage: "square.and.arrow.up") { export }
        }
        .scenePadding()
        .frame(width: 440, height: 300)
        .onChange(of: settings) { _, new in new.save() }
    }

    private var general: some View {
        Form {
            Picker("New diagram palette", selection: $settings.defaultPalette) {
                Text("Follow the Mac").tag(CanvasBackground?.none)
                ForEach(CanvasBackground.allCases) { Text($0.title).tag(CanvasBackground?.some($0)) }
            }
            Toggle("Show grid", isOn: $settings.showsGrid)
            Stepper("Grid size: \(settings.gridSize) pt", value: $settings.gridSize, in: AppSettings.gridSizeRange)
            Toggle("Page view", isOn: $settings.pageView)
            Picker("Default font", selection: $settings.defaultFont) {
                ForEach(fonts.contains(settings.defaultFont) ? fonts : [settings.defaultFont] + fonts, id: \.self) { Text($0).tag($0) }
            }
            Text("These apply to diagrams you create from now on.").font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }

    private var editing: some View {
        Form {
            Toggle("Snap to grid", isOn: $settings.snapsToGrid)
            Toggle("Snap to guides", isOn: $settings.snapsToGuides)
            Toggle("Connection arrows on hover", isOn: $settings.connectionArrows)
        }
        .formStyle(.grouped)
    }

    private var export: some View {
        Form {
            Picker("Format", selection: $settings.exportFormat) {
                ForEach(ExportOptions.Format.allCases) { Text($0.title).tag($0) }
            }
            Picker("PNG scale", selection: $settings.exportScale) {
                ForEach([CGFloat(1), 2, 3], id: \.self) { Text("\(Int($0))×").tag($0) }
            }
            Toggle("Transparent background", isOn: $settings.exportTransparent)
            Stepper("Border: \(Int(settings.exportBorder)) pt", value: $settings.exportBorder, in: ExportOptions.borderRange, step: 5)
            Toggle("Compressed .drawio", isOn: $settings.exportCompressed)
        }
        .formStyle(.grouped)
    }
}
