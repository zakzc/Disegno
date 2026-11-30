import SwiftUI
import UniformTypeIdentifiers

/// Temporary M1/M2 view: pick a `.drawio` file, see its pages drawn read-only, and its load warnings.
struct DebugDumpView: View {
    @State private var isImporting = false
    @State private var fileName = ""
    @State private var result: DrawioReadResult?
    @State private var errorMessage: String?
    @State private var pageID: String?
    @State private var palette = CanvasBackground.light

    private static let types: [UTType] = [UTType("com.jgraph.drawio"), .xml, .svg].compactMap { $0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button("Open .drawio File…") { isImporting = true }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
            if let result {
                HStack {
                    Text(fileName).font(.headline)
                    Spacer()
                    Picker("Page", selection: $pageID) {
                        ForEach(result.file.pages, id: \.id) { Text("\($0.name) (\($0.model.cells.count) cells)").tag(Optional($0.id)) }
                    }
                    .frame(maxWidth: 260)
                    Picker("Canvas", selection: $palette) {
                        ForEach(CanvasBackground.allCases) { Text($0.title).tag($0) }
                    }
                    .frame(maxWidth: 160)
                }
                if let page = result.file.pages.first(where: { $0.id == pageID }) ?? result.file.pages.first {
                    CanvasView(page: page, palette: palette)
                }
                if !result.warnings.isEmpty {
                    Text("\(result.warnings.count) warnings: \(result.warnings.first ?? "")")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Spacer()
            }
        }
        .padding()
        .frame(minWidth: 640, minHeight: 420)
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
            let read = try DrawioReader.read(data)
            result = read
            pageID = read.file.pages.first?.id
        } catch {
            errorMessage = "Could not open the file: \(error)"
        }
    }
}
