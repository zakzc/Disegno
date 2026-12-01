import SwiftUI

enum InspectorTab: String, CaseIterable, Identifiable {
    case style = "Style", text = "Text", arrange = "Arrange", edge = "Edge", diagram = "Diagram", layers = "Layers"
    var id: String { rawValue }
}

/// The right-hand Format panel. Its tabs follow the selection: shapes get Style, Text and Arrange,
/// edges get Edge, Text and Arrange, and with nothing selected the Diagram tab shows page settings.
struct InspectorView: View {
    let controller: CanvasController
    @Binding var tab: InspectorTab

    private var tabs: [InspectorTab] {
        let model = controller.model
        let kinds = Set(controller.session.selection.compactMap { model.cells[$0]?.kind })
        var result: [InspectorTab]
        if kinds.isEmpty {
            result = [.diagram]
        } else if kinds == [.edge] {
            result = [.edge, .text, .arrange]
        } else if kinds.contains(.edge) {
            result = [.style, .text, .arrange, .edge]
        } else {
            result = [.style, .text, .arrange]
        }
        return result + [.layers]
    }

    var body: some View {
        let available = tabs
        let shown = available.contains(tab) ? tab : available[0]
        VStack(spacing: 0) {
            Picker("Inspector", selection: Binding(get: { shown }, set: { tab = $0 })) {
                ForEach(available) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(10)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    switch shown {
                    case .style: StyleTab(controller: controller)
                    case .text: TextTab(controller: controller)
                    case .edge: EdgeTab(controller: controller)
                    case .arrange: ArrangeTab(controller: controller)
                    case .diagram: DiagramTab(controller: controller)
                    case .layers: LayersPanel(controller: controller)
                    }
                }
                .padding(12)
                .id(controller.session.selection.sorted().joined(separator: ","))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Format inspector")
    }
}

/// A raw style-string editor (draw.io's Edit Style).
struct EditStyleSheet: View {
    @State var text: String
    let onApply: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit Style").font(.headline)
            Text("The style is a list of key=value; pairs.").font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .frame(width: 420, height: 160)
                .border(.separator)
                .accessibilityLabel("Style")
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply") { onApply(text); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
    }
}

/// Asks for a name before saving the selection as a preset.
struct SavePresetSheet: View {
    @State private var name = ""
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Save Selection as Preset").font(.headline)
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(width: 300)
                .onSubmit(save)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
    }

    private func save() {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        onSave(name)
        dismiss()
    }
}

/// Edits a cell's custom properties: one name and value per row.
struct EditDataSheet: View {
    @State var properties: [DataProperty]
    let onApply: ([DataProperty]) -> Void
    @Environment(\.dismiss) private var dismiss

    private var hasInvalidName: Bool {
        properties.contains { !$0.key.isEmpty && !DataCommands.isValidName($0.key) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit Data").font(.headline)
            Text("Properties travel with the shape in the file. Names use letters, digits, _ - and . and start with a letter.")
                .font(.caption).foregroundStyle(.secondary)
            ScrollView {
                VStack(spacing: 6) {
                    ForEach($properties) { $property in
                        HStack {
                            TextField("Name", text: $property.key)
                                .frame(width: 130)
                                .accessibilityLabel("Property name")
                            TextField("Value", text: $property.value)
                                .accessibilityLabel("Property value")
                            Button("Remove", systemImage: "minus.circle") { properties.removeAll { $0.id == property.id } }
                                .labelStyle(.iconOnly).buttonStyle(.borderless)
                        }
                    }
                }
            }
            .frame(width: 420, height: 160)
            if hasInvalidName {
                Text("A property with a name that is not allowed will be left out.").font(.caption).foregroundStyle(.red)
            }
            HStack {
                Button("Add Property", systemImage: "plus") { properties.append(DataProperty(key: "", value: "")) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply") { onApply(properties); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
    }
}
