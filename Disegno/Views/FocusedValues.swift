import SwiftUI

/// What the focused window offers to the menu bar.
extension FocusedValues {
    @Entry var canvasModel: CanvasViewModel?
    @Entry var newDiagramAction: (() -> Void)?
    @Entry var importAction: (() -> Void)?
    @Entry var toggleGridAction: (() -> Void)?
    @Entry var toggleLibraryAction: (() -> Void)?
    @Entry var exportAction: (() -> Void)?
    @Entry var copyAsImageAction: (() -> Void)?
    @Entry var toggleInspectorAction: (() -> Void)?
    @Entry var toggleMinimapAction: (() -> Void)?
    @Entry var showLayersAction: (() -> Void)?
    @Entry var saveBackAction: (() -> Void)?
    @Entry var saveNewVersionAction: (() -> Void)?
}

extension FocusedValues {
    @Entry var canvasController: CanvasController?
}
