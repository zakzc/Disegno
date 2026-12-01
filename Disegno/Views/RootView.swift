import SwiftData
import SwiftUI

/// The Gallery, or the editor when a diagram is open. Also receives files from Finder ("Open With").
struct RootView: View {
    @Environment(\.modelContext) private var context
    @State private var openDiagram: Diagram?
    @State private var message: String?

    private var store: DiagramStore { DiagramStore(context: context) }

    var body: some View {
        Group {
            if let diagram = openDiagram {
                EditorView(diagram: diagram, store: store) { openDiagram = nil }
                    .id(diagram.id)
            } else {
                GalleryView(store: store, openDiagram: $openDiagram) { importFiles($0) }
            }
        }
        .frame(minWidth: 760, minHeight: 480)
        .onChange(of: ClaudeIntegration.shared.diagramToOpen) { _, diagram in
            guard let diagram else { return }
            openDiagram = diagram
            ClaudeIntegration.shared.diagramToOpen = nil
            NSApp.activate()
        }
        .onOpenURL { importFiles([$0]) }
        .task {
            do { try store.purgeExpired() } catch { message = "Could not clear old deleted diagrams: \(error.localizedDescription)" }
        }
        .alert("Import", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") {}
        } message: { Text(message ?? "") }
    }

    /// Adds a copy of each file to the library and opens the last one that worked.
    /// A file that fails adds nothing; the message says which and why.
    private func importFiles(_ urls: [URL]) {
        let service = ImportService(store: store)
        var problems: [String] = []
        var last: Diagram?
        for url in urls {
            guard url.isFileURL else {
                problems.append("“\(url.absoluteString)” was not imported: only files on this Mac can be opened.")
                continue
            }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                // Needs the bookmarks entitlement; without a bookmark "Save Back to Original" is simply unavailable.
                let bookmark = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
                let outcome = try service.importFile(
                    data: data, fileName: url.lastPathComponent, bookmark: bookmark, background: AppSettings.load().defaultPalette ?? .systemDefault
                )
                last = outcome.diagram
                if !outcome.warnings.isEmpty {
                    problems.append("“\(url.lastPathComponent)”: \(outcome.warnings.count) items were skipped or repaired.")
                }
            } catch {
                problems.append((error as? LocalizedError)?.errorDescription ?? "“\(url.lastPathComponent)” could not be read: \(error.localizedDescription)")
            }
        }
        if let last { openDiagram = last }
        if !problems.isEmpty { message = problems.joined(separator: "\n") }
    }
}
