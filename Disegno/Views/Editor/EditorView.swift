import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// One open diagram: the canvas with its floating controls and the page tabs.
struct EditorView: View {
    let diagram: Diagram
    let store: DiagramStore
    let onClose: () -> Void

    @State private var session: DiagramSession?
    @State private var canvas = CanvasViewModel()
    @State private var loadError: String?
    @State private var title = ""
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let session {
                content(session)
            } else if let loadError {
                ContentUnavailableView("This diagram can't be opened", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else {
                ProgressView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button("Gallery", systemImage: "chevron.left") { close() }
                    .help("Back to the Gallery")
            }
            ToolbarItem(placement: .principal) {
                TextField("Title", text: $title)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .frame(width: 260)
                    .onSubmit { rename() }
            }
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .task { open() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            do { try session?.flush() } catch { NSLog("Disegno: could not save on quit: \(error)") }
        }
        .focusedSceneValue(\.canvasModel, canvas)
        .focusedSceneValue(\.toggleGridAction, { session?.showsGrid.toggle() })
        .focusedSceneValue(\.saveBackAction, SourceFileService.hasSource(diagram) ? { saveBack() } : nil)
        .focusedSceneValue(\.saveNewVersionAction, { saveNewVersion() })
        .alert("Could not save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(errorMessage ?? "") }
    }

    @ViewBuilder
    private func content(_ session: DiagramSession) -> some View {
        let background = session.background
        ZStack {
            CanvasView(model: canvas, page: session.currentPage, palette: background, showsGrid: session.showsGrid)
                .ignoresSafeArea()

            VStack {
                BackgroundPicker(
                    background: Binding(get: { session.background }, set: { session.background = $0 }),
                    showsGrid: Binding(get: { session.showsGrid }, set: { session.showsGrid = $0 })
                )
                .padding(.top, 8)
                Spacer()
                HStack {
                    Spacer()
                    ZoomControls(model: canvas).padding(16)
                }
                PageTabBar(session: session)
            }
        }
        .onChange(of: session.currentPageID) { fitCurrentPage(session) }
    }

    private func rename() {
        do {
            try store.rename(diagram, to: title)
        } catch {
            NSLog("Disegno: could not rename: \(error)")
        }
        title = diagram.title
    }

    private func open() {
        title = diagram.title
        do {
            let opened = try DiagramSession(diagram: diagram, store: store)
            session = opened
            canvas.onChange = { [weak opened] transform in opened?.saveView(transform) }
            canvas.setContent(contentBounds(of: opened), savedView: diagram.savedView)
        } catch {
            loadError = "The stored file could not be read (\(error))."
        }
    }

    private func contentBounds(of session: DiagramSession) -> CGRect {
        DiagramRenderer(page: session.currentPage, palette: session.background).contentBounds()
    }

    private func fitCurrentPage(_ session: DiagramSession) {
        canvas.setContent(contentBounds(of: session), savedView: CanvasTransform())
    }

    // MARK: Writing files

    /// Overwrites the file this diagram was imported from, after asking.
    private func saveBack() {
        guard flushForExport() else { return }
        let name = diagram.sourceFileName ?? "the original file"
        let alert = NSAlert()
        alert.messageText = "Replace “\(name)”?"
        alert.informativeText = "The original file will be overwritten with the current version from Disegno. This can't be undone."
        alert.addButton(withTitle: "Replace")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try SourceFileService.saveBack(diagram)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Writes the current version to a new `.drawio` file; the original stays as it is.
    private func saveNewVersion() {
        guard flushForExport() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType("com.jgraph.drawio")].compactMap { $0 }
        panel.nameFieldStringValue = SourceFileService.newVersionName(for: diagram.sourceFileName, title: diagram.title)
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try SourceFileService.saveNewVersion(diagram, to: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Makes sure the library copy has every edit before it is written to a file.
    private func flushForExport() -> Bool {
        do {
            try session?.flush()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Saves the diagram and its card picture, then returns to the gallery.
    private func close() {
        if let session {
            do {
                try session.flush()
                diagram.thumbnail = ThumbnailService.png(for: session.file, palette: session.background, fitting: ThumbnailService.cardSize)
                try store.context.save()
            } catch {
                NSLog("Disegno: could not save on close: \(error)")
            }
        }
        onClose()
    }
}
