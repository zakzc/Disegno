import SwiftUI

/// The layers of the current page, front layer first: show/hide, lock, rename, reorder, delete,
/// and a button to move the selection onto a layer. Tapping a row makes it the layer new shapes go to.
struct LayersPanel: View {
    let controller: CanvasController
    @State private var renaming: String?
    @State private var draft = ""

    private var model: GraphModel { controller.model }

    var body: some View {
        InspectorSection(title: "Layers") {
            ForEach(LayerCommands.layers(in: model).reversed(), id: \.self) { id in
                row(id)
            }
            Button("Add Layer", systemImage: "plus") {
                controller.addLayer(named: "Layer \(LayerCommands.layers(in: model).count + 1)")
            }
            .controlSize(.small)
        }
    }

    private func row(_ id: String) -> some View {
        let cell = model.cells[id]
        let isActive = controller.activeLayer == id
        return HStack(spacing: 4) {
            Button(cell?.visible == true ? "Hide" : "Show", systemImage: cell?.visible == true ? "eye" : "eye.slash") {
                controller.setLayerVisible(id, !(cell?.visible ?? true))
            }
            Button(model.isLocked(id) ? "Unlock" : "Lock", systemImage: model.isLocked(id) ? "lock" : "lock.open") {
                controller.setLayerLocked(id, !model.isLocked(id))
            }
            if renaming == id {
                TextField("Name", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { controller.renameLayer(id, to: draft); renaming = nil }
            } else {
                Text(LayerCommands.name(of: id, in: model))
                    .fontWeight(isActive ? .semibold : .regular)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                    .onTapGesture(count: 2) { draft = LayerCommands.name(of: id, in: model); renaming = id }
                    .onTapGesture { controller.activeLayerID = id }
            }
            Menu {
                Button("Move Selection Here") { controller.moveSelection(toLayer: id) }.disabled(controller.session.selection.isEmpty)
                Button("Rename") { draft = LayerCommands.name(of: id, in: model); renaming = id }
                Button("Move Up") { controller.moveLayer(id, by: 1) }
                Button("Move Down") { controller.moveLayer(id, by: -1) }
                Divider()
                Button("Delete Layer", role: .destructive) { controller.deleteLayer(id) }
                    .disabled(LayerCommands.layers(in: model).count < 2)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Layer actions for \(LayerCommands.name(of: id, in: model))")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.vertical, 2)
        .padding(.horizontal, 4)
        .background(isActive ? Color.accentColor.opacity(0.15) : .clear, in: .rect(cornerRadius: 5))
    }
}
