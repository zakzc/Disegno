import SwiftUI

/// What the focused window offers to the menu bar.
extension FocusedValues {
    @Entry var canvasModel: CanvasViewModel?
    @Entry var newDiagramAction: (() -> Void)?
    @Entry var importAction: (() -> Void)?
    @Entry var toggleGridAction: (() -> Void)?
    @Entry var saveBackAction: (() -> Void)?
    @Entry var saveNewVersionAction: (() -> Void)?
}
