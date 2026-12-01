import AppKit
import SwiftUI

/// A label on the left and a control on the right, the way the inspector lays out every row.
struct InspectorRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            content
        }
    }
}

/// A small text field that shows `current` ("—" when the selection differs) and hands back what was typed on ⏎.
struct ValueField: View {
    let title: String
    let current: String
    var width: CGFloat = 64
    let commit: (String) -> Void
    @State private var draft = ""

    var body: some View {
        InspectorRow(title: title) {
            TextField("—", text: $draft)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .frame(width: width)
                .onSubmit { commit(draft); draft = current }
                .onAppear { draft = current }
                .onChange(of: current) { draft = current }
                .accessibilityLabel(title)
        }
    }
}

func formatNumber(_ value: Double) -> String {
    value == value.rounded() ? String(Int(value)) : String(format: "%.2f", value)
}

/// A number stored in a style key (stroke width, font size…).
struct NumberRow: View {
    let title: String
    let key: String
    let controller: CanvasController
    let fallback: Double
    var range: ClosedRange<Double> = 0...10_000

    var body: some View {
        let value = controller.styleValue(key)
        ValueField(title: title, current: text(value)) { typed in
            guard let number = Double(typed.trimmingCharacters(in: .whitespaces)), number.isFinite else { return }
            controller.setStyle(key, formatNumber(min(max(number, range.lowerBound), range.upperBound)))
        }
    }

    private func text(_ value: StyleValue) -> String {
        switch value {
        case .value(let text): text
        case .unset: formatNumber(fallback)
        case .mixed: ""
        }
    }
}

/// A colour stored in a style key, with a "None" button for `none`.
struct ColorRow: View {
    let title: String
    let key: String
    let controller: CanvasController
    var fallback: Color = .gray
    var allowsNone = true

    var body: some View {
        let value = controller.styleValue(key)
        InspectorRow(title: title) {
            if value == .mixed { Text("—").foregroundStyle(.secondary) }
            if allowsNone {
                Button("None") { controller.setStyle(key, "none") }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .opacity(value == .value("none") ? 1 : 0.6)
                    .accessibilityLabel("\(title): none")
            }
            ColorPicker(title, selection: Binding(get: { color(for: value) }, set: { write($0) }), supportsOpacity: false)
                .labelsHidden()
        }
    }

    private func color(for value: StyleValue) -> Color {
        guard case .value(let text) = value, let rgb = StyleColor.rgb(from: text) else { return fallback }
        return Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    private func write(_ color: Color) {
        guard let converted = NSColor(color).usingColorSpace(.sRGB) else { return }
        controller.setStyle(key, StyleColor.hex(red: converted.redComponent, green: converted.greenComponent, blue: converted.blueComponent))
    }
}

/// A style flag (`rounded=1`).
struct FlagRow: View {
    let title: String
    let key: String
    let controller: CanvasController
    var on = "1"

    var body: some View {
        let value = controller.styleValue(key)
        InspectorRow(title: title) {
            if value == .mixed { Text("—").foregroundStyle(.secondary) }
            Toggle(title, isOn: Binding(get: { value == .value(on) }, set: { controller.setStyle(key, $0 ? on : nil) }))
                .labelsHidden()
        }
    }
}

/// One of a few values for a style key; the first option is also what an unset key means.
struct ChoiceRow: View {
    let title: String
    let key: String
    let controller: CanvasController
    /// (label, value). A `nil` value removes the key.
    let options: [(String, String?)]

    private static let mixedTag = "\u{1}mixed"

    var body: some View {
        let value = controller.styleValue(key)
        InspectorRow(title: title) {
            Picker(title, selection: Binding(
                get: { tag(for: value) },
                set: { if $0 != Self.mixedTag { controller.setStyle(key, $0.isEmpty ? nil : $0) } }
            )) {
                if value == .mixed { Text("—").tag(Self.mixedTag) }
                ForEach(options.indices, id: \.self) { Text(options[$0].0).tag(options[$0].1 ?? "") }
            }
            .labelsHidden()
            .frame(maxWidth: 140)
        }
    }

    private func tag(for value: StyleValue) -> String {
        switch value {
        case .mixed: Self.mixedTag
        case .unset: ""
        case .value(let text): options.contains { $0.1 == text } ? text : ""
        }
    }
}

struct InspectorSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content
        }
        .padding(.vertical, 6)
    }
}
