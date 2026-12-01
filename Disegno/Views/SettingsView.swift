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
            Tab("Claude", systemImage: "sparkles") { ClaudeSettings() }
        }
        .scenePadding()
        .frame(width: 480, height: 340)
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

/// "Allow Claude to connect" and how to add Disegno to Claude Code.
private struct ClaudeSettings: View {
    private let integration = ClaudeIntegration.shared
    @State private var copied = false

    var body: some View {
        Form {
            Toggle("Allow Claude to connect", isOn: Binding(get: { integration.isEnabled }, set: { integration.setEnabled($0) }))
            if let error = integration.error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            Text("Claude can make and edit its own diagrams here. It cannot see the diagrams you made, and it cannot delete any diagram. Nothing leaves this Mac.")
                .font(.caption).foregroundStyle(.secondary)
            LabeledContent("Status", value: integration.isClientConnected ? "Claude is connected" : (integration.isEnabled ? "Waiting for Claude" : "Off"))
            Text(integration.addCommand)
                .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            Button(copied ? "Copied" : "Copy Command", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(integration.addCommand, forType: .string)
                copied = true
            }
            .accessibilityIdentifier("copyClaudeCommand")
        }
        .formStyle(.grouped)
    }
}
