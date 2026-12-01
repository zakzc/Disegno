import Foundation

/// What the Format inspector, the Arrange menu and the layers panel do to the selection and the page.
/// Every call is one undo step.
extension CanvasController {
    private var selection: Set<String> { session.selection }

    // MARK: Format

    func styleValue(_ key: String) -> StyleValue { FormatCommands.value(key, of: selection, in: model) }

    func setStyle(_ key: String, _ value: String?) {
        perform(FormatCommands.set(key, to: value, for: selection, in: model), "Format")
    }

    func setStyles(_ changes: [String: String?]) {
        perform(FormatCommands.set(changes, for: selection, in: model), "Format")
    }

    func fontStyleState(_ bit: FontStyleBit) -> Bool? { FormatCommands.fontStyleState(bit, of: selection, in: model) }

    func toggleFontStyle(_ bit: FontStyleBit) {
        perform(FormatCommands.toggleFontStyle(bit, for: selection, in: model), "Format Text")
    }

    var routing: EdgeRouting? { FormatCommands.routing(of: selection, in: model) }

    func setRouting(_ routing: EdgeRouting) {
        perform(FormatCommands.setRouting(routing, for: selection, in: model), "Change Routing")
    }

    func apply(_ quick: QuickStyle) {
        perform(FormatCommands.apply(quick, for: selection, in: model), "Apply Style")
    }

    /// The style text of the one selected cell, for Edit Style…; `nil` unless exactly one is selected.
    var rawStyle: String? {
        guard selection.count == 1, let id = selection.first, let cell = model.cells[id],
              cell.kind != .layer, cell.kind != .root else { return nil }
        return cell.style.serialized()
    }

    func setRawStyle(_ text: String) {
        guard selection.count == 1, let id = selection.first else { return }
        perform(FormatCommands.setRawStyle(text, for: id, in: model), "Edit Style")
    }

    // MARK: Arrange

    func align(_ edge: AlignEdge) { perform(ArrangeCommands.align(selection, edge, in: model), "Align") }
    func distribute(_ axis: DistributeAxis) { perform(ArrangeCommands.distribute(selection, axis, in: model), "Distribute") }
    func bringForward() { perform(ArrangeCommands.bringForward(selection, in: model), "Bring Forward") }
    func sendBackward() { perform(ArrangeCommands.sendBackward(selection, in: model), "Send Backward") }
    func flip(horizontal: Bool) { perform(ArrangeCommands.flip(selection, horizontal: horizontal, in: model), "Flip") }
    func setRotation(_ degrees: Double) { perform(ArrangeCommands.setRotation(degrees, for: selection, in: model), "Rotate") }
    func toggleCollapsed() { perform(ArrangeCommands.toggleCollapsed(selection, in: model), "Collapse or Expand") }
    func removeFromGroup() { perform(ArrangeCommands.removeFromGroup(selection, in: model), "Remove from Group") }

    func setFrame(x: Double? = nil, y: Double? = nil, width: Double? = nil, height: Double? = nil) {
        guard selection.count == 1, let id = selection.first else { return }
        perform(ArrangeCommands.setFrame(id, x: x, y: y, width: width, height: height, in: model), "Arrange")
    }

    func group() {
        guard let result = ArrangeCommands.group(selection, in: model) else { return }
        perform(result.operation, "Group")
        session.selection = [result.groupID]
    }

    func ungroup() {
        guard let result = ArrangeCommands.ungroup(selection, in: model) else { return }
        perform(result.operation, "Ungroup")
        session.selection = Set(result.children)
    }

    // MARK: Layers

    /// The layer new shapes go to: the one picked, else the lowest layer that is shown and not locked.
    var activeLayer: String? {
        let layers = LayerCommands.layers(in: model)
        func usable(_ id: String) -> Bool { model.cells[id]?.visible == true && !model.isLocked(id) }
        if let picked = activeLayerID, layers.contains(picked), usable(picked) { return picked }
        return layers.first(where: usable) ?? layers.first
    }

    @discardableResult
    func addLayer(named name: String) -> String? {
        let result = LayerCommands.add(named: name, in: model)
        perform(result.operation, "Add Layer")
        guard model.cells[result.id] != nil else { return nil }
        activeLayerID = result.id
        return result.id
    }

    func renameLayer(_ id: String, to name: String) { perform(LayerCommands.rename(id, to: name, in: model), "Rename Layer") }
    func deleteLayer(_ id: String) {
        perform(LayerCommands.delete(id, in: model), "Delete Layer")
        if activeLayerID == id { activeLayerID = nil }
    }
    func moveLayer(_ id: String, by step: Int) { perform(LayerCommands.move(id, by: step, in: model), "Reorder Layers") }

    func setLayerVisible(_ id: String, _ visible: Bool) {
        perform(LayerCommands.setVisible(id, visible, in: model), visible ? "Show Layer" : "Hide Layer")
        dropUnselectable()
    }

    func setLayerLocked(_ id: String, _ locked: Bool) {
        perform(LayerCommands.setLocked(id, locked, in: model), locked ? "Lock Layer" : "Unlock Layer")
        dropUnselectable()
    }

    func moveSelection(toLayer layer: String) {
        perform(LayerCommands.moveToLayer(selection, layer: layer, in: model), "Move to Layer")
    }

    private func dropUnselectable() {
        session.selection = session.selection.filter { model.isVisible($0) && !model.isLocked($0) }
    }

    // MARK: My Presets

    /// Saves the selected shapes as a preset named `name`; `nil` when nothing is selected.
    func saveSelectionAsPreset(named name: String, in store: UserPresetStore = .standard) throws -> Preset? {
        guard !selection.isEmpty, let xml = Clipboard.xml(for: selection, in: model, endpoints: routeEnds) else { return nil }
        return try store.save(name: name, xml: xml)
    }
}

// MARK: Edit Data

extension CanvasController {
    /// The custom properties of the one selected cell, for Edit Data…; `nil` unless exactly one cell is selected.
    var dataProperties: [DataProperty]? {
        guard let id = singleEditableSelection, let cell = model.cells[id] else { return nil }
        return DataCommands.properties(of: cell)
    }

    func setData(_ properties: [DataProperty]) {
        guard let id = singleEditableSelection, let cell = model.cells[id] else { return }
        let label: String, tag: String
        switch cell.value {
        case .text(let text): (label, tag) = (text, "object")
        case .object(let existingTag, let existingLabel, _): (label, tag) = (existingLabel, existingTag)
        }
        perform(DataCommands.setProperties(properties, for: id, label: label, tag: tag), "Edit Data")
    }

    private var singleEditableSelection: String? {
        guard selection.count == 1, let id = selection.first, let cell = model.cells[id],
              cell.kind == .vertex || cell.kind == .edge else { return nil }
        return id
    }
}

// MARK: Settings

extension CanvasController {
    /// Takes the editing preferences from the Settings window.
    func apply(_ settings: AppSettings) {
        snapsToGrid = settings.snapsToGrid
        snapsToGuides = settings.snapsToGuides
        showsConnectionArrows = settings.connectionArrows
    }
}
