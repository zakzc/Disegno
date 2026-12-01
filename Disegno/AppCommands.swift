import SwiftUI

/// Menu bar commands that act on the focused window.
struct AppCommands: Commands {
    @FocusedValue(\.canvasModel) private var canvas
    @FocusedValue(\.newDiagramAction) private var newDiagram
    @FocusedValue(\.importAction) private var importFile
    @FocusedValue(\.toggleGridAction) private var toggleGrid
    @FocusedValue(\.toggleLibraryAction) private var toggleLibrary
    @FocusedValue(\.canvasController) private var editor
    @FocusedValue(\.exportAction) private var export
    @FocusedValue(\.copyAsImageAction) private var copyAsImage
    @FocusedValue(\.toggleInspectorAction) private var toggleInspector
    @FocusedValue(\.showLayersAction) private var showLayers
    @FocusedValue(\.toggleMinimapAction) private var toggleMinimap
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
            Button("Export…") { export?() }
                .keyboardShortcut("e")
                .disabled(export == nil)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Duplicate") { editor?.duplicate() }
                .keyboardShortcut("d")
                .disabled(editor == nil)
            Button("Select Vertices") { editor?.selectVertices() }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(editor == nil)
            Button("Select Edges") { editor?.selectEdges() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(editor == nil)
            Divider()
            Button("Find…") { editor?.showsFind = true }
                .keyboardShortcut("f")
                .disabled(editor == nil)
            Divider()
            Button("Set as Default Style") { editor?.setSelectionAsDefaultStyle() }
                .disabled(editor == nil)
            Button("Clear Default Style") { editor?.clearDefaultStyles() }
                .disabled(editor == nil)
            Divider()
            Button("Copy as Image") { copyAsImage?() }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(copyAsImage == nil)
            Button("Save Selection as Preset…") { editor?.request = .savePreset }
                .disabled(editor?.session.selection.isEmpty ?? true)
        }
        CommandMenu("Arrange") {
            Button("Bring to Front") { editor?.bringToFront() }
                .keyboardShortcut("f", modifiers: [.command, .shift])
            Button("Bring Forward") { editor?.bringForward() }
            Button("Send Backward") { editor?.sendBackward() }
            Button("Send to Back") { editor?.sendToBack() }
                .keyboardShortcut("b", modifiers: [.command, .shift])
            Divider()
            Button("Group") { editor?.group() }
                .keyboardShortcut("g")
            Button("Ungroup") { editor?.ungroup() }
                .keyboardShortcut("u", modifiers: [.command, .shift])
            Button("Remove from Group") { editor?.removeFromGroup() }
            Button("Collapse or Expand") { editor?.toggleCollapsed() }
            Divider()
            Menu("Align") {
                Button("Left") { editor?.align(.left) }
                Button("Center") { editor?.align(.center) }
                Button("Right") { editor?.align(.right) }
                Button("Top") { editor?.align(.top) }
                Button("Middle") { editor?.align(.middle) }
                Button("Bottom") { editor?.align(.bottom) }
            }
            Menu("Distribute") {
                Button("Horizontally") { editor?.distribute(.horizontal) }
                Button("Vertically") { editor?.distribute(.vertical) }
            }
            Button("Flip Horizontal") { editor?.flip(horizontal: true) }
            Button("Flip Vertical") { editor?.flip(horizontal: false) }
            Divider()
            Button("Edit Style…") { editor?.request = .editStyle }
                .keyboardShortcut("e", modifiers: [.command, .option])
                .disabled(editor?.rawStyle == nil)
            Button("Edit Data…") { editor?.request = .editData }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(editor?.dataProperties == nil)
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
            Button("Show or Hide Shapes") { toggleLibrary?() }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(toggleLibrary == nil)
            Button("Show or Hide Format Panel") { toggleInspector?() }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .disabled(toggleInspector == nil)
            Button("Show Layers") { showLayers?() }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(showLayers == nil)
            Button("Show or Hide Minimap") { toggleMinimap?() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(toggleMinimap == nil)
            Button("Toggle Grid") { toggleGrid?() }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(toggleGrid == nil)
        }
    }
}
