import SwiftUI
import UniformTypeIdentifiers

/// Temporary M1 view: pick a `.drawio` file and list its pages, cell counts and load warnings.
struct DebugDumpView: View {
    @State private var isImporting = false
    @State private var fileName = ""
    @State private var result: DrawioReadResult?
    @State private var errorMessage: String?

    private static let types: [UTType] = [UTType("com.jgraph.drawio"), .xml, .svg].compactMap { $0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button("Open .drawio File…") { isImporting = true }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
            if let result {
                Text(fileName).font(.headline)
                List(result.file.pages, id: \.id) { page in
                    HStack {
                        Text(page.name)
                        Spacer()
                        Text("\(page.model.cells.count) cells").foregroundStyle(.secondary)
                    }
                }
                if !result.warnings.isEmpty {
                    Text("Warnings").font(.headline)
                    List(result.warnings, id: \.self) { Text($0).font(.caption) }
                }
            } else {
                Spacer()
            }
        }
        .padding()
        .frame(minWidth: 480, minHeight: 320)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: Self.types) { outcome in
            load(outcome)
        }
    }

    private func load(_ outcome: Result<URL, Error>) {
        result = nil
        errorMessage = nil
        do {
            let url = try outcome.get()
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            fileName = url.lastPathComponent
            result = try DrawioReader.read(data)
        } catch {
            errorMessage = "Could not open the file: \(error)"
        }
    }
}
