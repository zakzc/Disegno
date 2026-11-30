import SwiftUI

/// Menu bar commands that act on the focused window.
struct AppCommands: Commands {
    @FocusedValue(\.canvasModel) private var canvas
    @FocusedValue(\.newDiagramAction) private var newDiagram
    @FocusedValue(\.importAction) private var importFile
    @FocusedValue(\.toggleGridAction) private var toggleGrid
    @FocusedValue(\.saveBackAction) private var saveBack
    @FocusedValue(\.saveNewVersionAction) private var saveNewVersion

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Diagram") { newDiagram?() }
                .keyboardShortcut("n")
                .disabled(newDiagram == nil)
            Button("Import…") { importFile?() }
                .keyboardShortcut("o")
                .disabled(importFile == nil)
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save Back to Original…") { saveBack?() }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(saveBack == nil)
            Button("Save as New Version…") { saveNewVersion?() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(saveNewVersion == nil)
        }
        CommandGroup(after: .toolbar) {
            Divider()
            Button("Zoom In") { canvas?.zoomIn() }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(canvas == nil)
            Button("Zoom In (alternate)") { canvas?.zoomIn() }
                .keyboardShortcut("=", modifiers: .command)
                .disabled(canvas == nil)
            Button("Zoom Out") { canvas?.zoomOut() }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(canvas == nil)
            Button("Actual Size") { canvas?.actualSize() }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(canvas == nil)
            Button("Fit to Window") { canvas?.fit() }
                .keyboardShortcut("9", modifiers: .command)
                .disabled(canvas == nil)
            Button("Toggle Grid") { toggleGrid?() }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(toggleGrid == nil)
        }
    }
}
