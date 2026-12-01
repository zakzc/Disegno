import SwiftUI

/// Asks how to export: format and its options. The file name and place come from the save panel afterwards.
struct ExportSheet: View {
    @State var options = AppSettings.load().exportOptions
    let hasSelection: Bool
    let onExport: (ExportOptions) -> Void
    @Environment(\.dismiss) private var dismiss

    private var isPicture: Bool { options.format != .drawio }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Export").font(.headline)
            Picker("Format", selection: $options.format) {
                ForEach(ExportOptions.Format.allCases) { Text($0.title).tag($0) }
            }
            if options.format == .png || options.format == .svg {
                Picker("Scale", selection: $options.scale) {
                    ForEach([CGFloat(1), 2, 3], id: \.self) { Text("\(Int($0))×").tag($0) }
                }
                .pickerStyle(.segmented)
            }
            if isPicture {
                Toggle("Transparent background", isOn: $options.transparent)
                Stepper("Border: \(Int(options.border)) pt", value: $options.border, in: ExportOptions.borderRange, step: 5)
            }
            if options.format == .drawio {
                Toggle("Compressed", isOn: $options.compressed)
            }
            Toggle("Selection only", isOn: $options.selectionOnly)
                .disabled(!hasSelection)
            if options.format == .svg {
                Text("The SVG holds the diagram, so it reopens editable in Disegno and draw.io. Its picture is a bitmap.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Export…") { onExport(options); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 340)
    }
}
