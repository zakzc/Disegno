import SwiftUI

struct StyleTab: View {
    let controller: CanvasController

    var body: some View {
        InspectorSection(title: "Quick styles") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 34), spacing: 6)], spacing: 6) {
                ForEach(QuickStyle.all) { quick in
                    Button { controller.apply(quick) } label: {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(color(quick.fill))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(color(quick.stroke), lineWidth: 2))
                            .frame(width: 34, height: 24)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Quick style \(quick.fill)")
                }
            }
        }
        InspectorSection(title: "Fill") {
            ColorRow(title: "Color", key: "fillColor", controller: controller, fallback: .white)
            ColorRow(title: "Gradient", key: "gradientColor", controller: controller, fallback: .white)
            ChoiceRow(title: "Direction", key: "gradientDirection", controller: controller, options: [
                ("Down", nil), ("Up", "north"), ("Right", "east"), ("Left", "west"),
            ])
        }
        InspectorSection(title: "Line") {
            ColorRow(title: "Color", key: "strokeColor", controller: controller, fallback: .black)
            NumberRow(title: "Width", key: "strokeWidth", controller: controller, fallback: 1, range: 0...100)
            FlagRow(title: "Dashed", key: "dashed", controller: controller)
            FlagRow(title: "Dotted", key: "dashPattern", controller: controller, on: "1 4")
        }
        InspectorSection(title: "Effects") {
            NumberRow(title: "Opacity %", key: "opacity", controller: controller, fallback: 100, range: 0...100)
            FlagRow(title: "Rounded", key: "rounded", controller: controller)
            FlagRow(title: "Shadow", key: "shadow", controller: controller)
        }
    }

    private func color(_ hex: String) -> Color {
        guard let rgb = StyleColor.rgb(from: hex) else { return .gray }
        return Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

struct TextTab: View {
    let controller: CanvasController

    var body: some View {
        InspectorSection(title: "Font") {
            ChoiceRow(title: "Family", key: "fontFamily", controller: controller, options: [
                ("Default", nil), ("Helvetica", "Helvetica"), ("Arial", "Arial"), ("Times New Roman", "Times New Roman"),
                ("Courier New", "Courier New"), ("Verdana", "Verdana"), ("Georgia", "Georgia"),
            ])
            NumberRow(title: "Size", key: "fontSize", controller: controller, fallback: 12, range: 1...400)
            HStack {
                ForEach([("bold", FontStyleBit.bold, "Bold"), ("italic", .italic, "Italic"), ("underline", .underline, "Underline")], id: \.2) { symbol, bit, name in
                    Toggle(isOn: Binding(get: { controller.fontStyleState(bit) == true }, set: { _ in controller.toggleFontStyle(bit) })) {
                        Image(systemName: symbol)
                    }
                    .toggleStyle(.button)
                    .accessibilityLabel(name)
                    .help(name)
                }
                if controller.fontStyleState(.bold) == nil || controller.fontStyleState(.italic) == nil || controller.fontStyleState(.underline) == nil {
                    Text("—").foregroundStyle(.secondary)
                }
            }
            ColorRow(title: "Color", key: "fontColor", controller: controller, fallback: .black, allowsNone: false)
        }
        InspectorSection(title: "Alignment") {
            ChoiceRow(title: "Horizontal", key: "align", controller: controller, options: [("Center", nil), ("Left", "left"), ("Right", "right")])
            ChoiceRow(title: "Vertical", key: "verticalAlign", controller: controller, options: [("Middle", nil), ("Top", "top"), ("Bottom", "bottom")])
            ChoiceRow(title: "Position", key: "verticalLabelPosition", controller: controller, options: [("Inside", nil), ("Above", "top"), ("Below", "bottom")])
            FlagRow(title: "Wrap text", key: "whiteSpace", controller: controller, on: "wrap")
        }
        InspectorSection(title: "Spacing") {
            NumberRow(title: "Spacing", key: "spacing", controller: controller, fallback: 2, range: 0...500)
            ColorRow(title: "Label background", key: "labelBackgroundColor", controller: controller, fallback: .white)
        }
    }
}

struct EdgeTab: View {
    let controller: CanvasController

    private static let arrows: [(String, String?)] = [
        ("None", "none"), ("Classic", "classic"), ("Block", "block"), ("Open", "open"), ("Oval", "oval"),
        ("Diamond", "diamond"), ("Thin diamond", "diamondThin"), ("Cross", "cross"),
    ]

    var body: some View {
        InspectorSection(title: "Line") {
            InspectorRow(title: "Routing") {
                if controller.routing == nil { Text("—").foregroundStyle(.secondary) }
                Picker("Routing", selection: Binding(
                    get: { controller.routing ?? .straight }, set: { controller.setRouting($0) }
                )) {
                    ForEach(EdgeRouting.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(maxWidth: 140)
            }
            ColorRow(title: "Color", key: "strokeColor", controller: controller, fallback: .black)
            NumberRow(title: "Width", key: "strokeWidth", controller: controller, fallback: 1, range: 0...100)
            FlagRow(title: "Dashed", key: "dashed", controller: controller)
            FlagRow(title: "Rounded corners", key: "rounded", controller: controller)
        }
        InspectorSection(title: "Start") {
            ChoiceRow(title: "Arrow", key: "startArrow", controller: controller, options: Self.arrows)
            NumberRow(title: "Size", key: "startSize", controller: controller, fallback: 6, range: 1...100)
        }
        InspectorSection(title: "End") {
            ChoiceRow(title: "Arrow", key: "endArrow", controller: controller, options: Self.arrows)
            NumberRow(title: "Size", key: "endSize", controller: controller, fallback: 6, range: 1...100)
        }
    }
}

struct ArrangeTab: View {
    let controller: CanvasController

    private var selection: Set<String> { controller.session.selection }
    private var single: String? { selection.count == 1 ? selection.first : nil }

    var body: some View {
        if let id = single, controller.model.cells[id]?.kind == .vertex, let box = controller.model.absoluteBounds(of: id) {
            InspectorSection(title: "Frame") {
                ValueField(title: "X", current: formatNumber(box.minX)) { if let v = Double($0) { controller.setFrame(x: v) } }
                ValueField(title: "Y", current: formatNumber(box.minY)) { if let v = Double($0) { controller.setFrame(y: v) } }
                ValueField(title: "Width", current: formatNumber(box.width)) { if let v = Double($0) { controller.setFrame(width: v) } }
                ValueField(title: "Height", current: formatNumber(box.height)) { if let v = Double($0) { controller.setFrame(height: v) } }
            }
        }
        InspectorSection(title: "Rotation and flip") {
            NumberRow(title: "Rotation °", key: "rotation", controller: controller, fallback: 0, range: -360...360)
            HStack {
                Button("Flip Horizontal", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right") { controller.flip(horizontal: true) }
                Button("Flip Vertical", systemImage: "arrow.up.and.down.righttriangle.up.righttriangle.down") { controller.flip(horizontal: false) }
            }
            .labelStyle(.iconOnly)
        }
        InspectorSection(title: "Order") {
            HStack {
                Button("To Front", systemImage: "square.3.layers.3d.top.filled") { controller.bringToFront() }
                Button("Forward", systemImage: "square.2.layers.3d.top.filled") { controller.bringForward() }
                Button("Backward", systemImage: "square.2.layers.3d.bottom.filled") { controller.sendBackward() }
                Button("To Back", systemImage: "square.3.layers.3d.bottom.filled") { controller.sendToBack() }
            }
            .labelStyle(.iconOnly)
            .disabled(selection.isEmpty)
        }
        InspectorSection(title: "Align and distribute") {
            HStack {
                ForEach(alignButtons, id: \.1) { edge, name, symbol in
                    Button(name, systemImage: symbol) { controller.align(edge) }
                }
            }
            .labelStyle(.iconOnly)
            .disabled(selection.count < 2)
            HStack {
                Button("Distribute Horizontally", systemImage: "distribute.horizontal.center") { controller.distribute(.horizontal) }
                Button("Distribute Vertically", systemImage: "distribute.vertical.center") { controller.distribute(.vertical) }
            }
            .labelStyle(.iconOnly)
            .disabled(selection.count < 3)
        }
        InspectorSection(title: "Group") {
            HStack {
                Button("Group") { controller.group() }.disabled(selection.count < 2)
                Button("Ungroup") { controller.ungroup() }
                Button("Remove from Group") { controller.removeFromGroup() }
            }
            .controlSize(.small)
            .disabled(selection.isEmpty)
            Button("Collapse or Expand") { controller.toggleCollapsed() }.controlSize(.small).disabled(selection.isEmpty)
        }
        Button("Edit Style…") { controller.request = .editStyle }
            .disabled(controller.rawStyle == nil)
    }

    private var alignButtons: [(AlignEdge, String, String)] {
        [
            (.left, "Align Left", "align.horizontal.leading"), (.center, "Align Center", "align.horizontal.center"),
            (.right, "Align Right", "align.horizontal.trailing"), (.top, "Align Top", "align.vertical.top"),
            (.middle, "Align Middle", "align.vertical.center"), (.bottom, "Align Bottom", "align.vertical.bottom"),
        ]
    }
}

struct DiagramTab: View {
    let controller: CanvasController
    var session: DiagramSession { controller.session }

    var body: some View {
        InspectorSection(title: "Canvas") {
            InspectorRow(title: "Background") {
                Picker("Background", selection: Binding(get: { session.background }, set: { session.background = $0 })) {
                    ForEach(CanvasBackground.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(maxWidth: 140)
            }
            InspectorRow(title: "Grid") {
                Toggle("Grid", isOn: Binding(get: { session.showsGrid }, set: { session.showsGrid = $0 })).labelsHidden()
            }
            ValueField(title: "Grid size", current: formatNumber(Double(controller.gridSize))) { typed in
                if let size = Double(typed), size >= 1, size <= 1000 { session.setPageAttribute("gridSize", formatNumber(size)) }
            }
            InspectorRow(title: "Page view") {
                Toggle("Page view", isOn: Binding(
                    get: { session.pageAttribute("page") == "1" }, set: { session.setPageAttribute("page", $0 ? "1" : "0") }
                )).labelsHidden()
            }
        }
        InspectorSection(title: "Default style for new shapes") {
            Text(session.defaultVertexStyle ?? "Shape: none").font(.caption).foregroundStyle(.secondary).lineLimit(2)
            Text(session.defaultEdgeStyle ?? "Edge: none").font(.caption).foregroundStyle(.secondary).lineLimit(2)
            Button("Clear Default Styles") { controller.clearDefaultStyles() }
                .disabled(session.defaultVertexStyle == nil && session.defaultEdgeStyle == nil)
        }
    }
}
