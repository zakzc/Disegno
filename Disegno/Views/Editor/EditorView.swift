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
    @State private var controller: CanvasController?
    @Environment(\.undoManager) private var undoManager
    @State private var loadError: String?
    @State private var title = ""
    @State private var errorMessage: String?
    @State private var showsLibrary = true
    @State private var centerInsertions = 0
    @State private var sections: [LibrarySection] = []
    @State private var builtInPresets: [Preset] = []
    @State private var showsInspector = false
    @State private var showsExport = false
    @State private var showsMinimap = false
    @State private var inspectorTab = InspectorTab.diagram
    private let presetStore = UserPresetStore.standard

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
            ToolbarItem(placement: .navigation) {
                Button("Shapes", systemImage: "sidebar.left") { showsLibrary.toggle() }
                    .help("Show or Hide Shapes (⌥⌘S)")
            }
            ToolbarItem(placement: .primaryAction) {
                if ClaudeIntegration.shared.isClientConnected {
                    Button("Claude connected", systemImage: "sparkles") { ClaudeIntegration.shared.disconnect() }
                        .help("Claude is connected. Click to disconnect.")
                        .accessibilityIdentifier("claudeConnected")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Format", systemImage: "sidebar.right") { showsInspector.toggle() }
                    .help("Show or Hide the Format Panel (⌥⌘I)")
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
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            controller?.apply(AppSettings.load())
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            do { try session?.flush() } catch { NSLog("Disegno: could not save on quit: \(error)") }
        }
        .focusedSceneValue(\.canvasModel, canvas)
        .focusedSceneValue(\.canvasController, controller)
        .onChange(of: undoManager, initial: true) { _, manager in session?.undoManager = manager }
        .focusedSceneValue(\.toggleGridAction, { session?.showsGrid.toggle() })
        .focusedSceneValue(\.exportAction, { showsExport = true })
        .focusedSceneValue(\.copyAsImageAction, { copyAsImage() })
        .focusedSceneValue(\.toggleInspectorAction, { showsInspector.toggle() })
        .focusedSceneValue(\.toggleMinimapAction, { showsMinimap.toggle() })
        .focusedSceneValue(\.showLayersAction, { inspectorTab = .layers; showsInspector = true })
        .focusedSceneValue(\.saveBackAction, SourceFileService.hasSource(diagram) ? { saveBack() } : nil)
        .focusedSceneValue(\.saveNewVersionAction, { saveNewVersion() })
        .alert("Could not save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(errorMessage ?? "") }
    }

    @ViewBuilder
    private func content(_ session: DiagramSession) -> some View {
        HStack(spacing: 0) {
            if showsLibrary {
                ShapeLibraryView(
                    sections: sections, palette: session.background, onInsert: { insertAtCenter($0) },
                    onRenamePreset: { item, name in renamePreset(item, to: name) },
                    onDeletePreset: { item in deletePreset(item) }
                )
                Divider()
            }
            canvasArea(session)
        }
        .onChange(of: session.currentPageID) { fitCurrentPage(session) }
        .onChange(of: session.background) { _, background in controller?.palette = background }
        .focusedSceneValue(\.toggleLibraryAction, { showsLibrary.toggle() })
        .inspector(isPresented: $showsInspector) {
            if let controller {
                InspectorView(controller: controller, tab: $inspectorTab)
                    .inspectorColumnWidth(min: 260, ideal: 300, max: 420)
            }
        }
        .sheet(isPresented: $showsExport) {
            ExportSheet(hasSelection: !session.selection.isEmpty) { export($0) }
        }
        .sheet(item: Binding(get: { controller?.request }, set: { controller?.request = $0 })) { request in
            switch request {
            case .editStyle:
                EditStyleSheet(text: controller?.rawStyle ?? "") { controller?.setRawStyle($0) }
            case .editData:
                EditDataSheet(properties: controller?.dataProperties ?? []) { controller?.setData($0) }
            case .savePreset:
                SavePresetSheet { savePreset(named: $0) }
            }
        }
    }

    private func canvasArea(_ session: DiagramSession) -> some View {
        ZStack {
            if let controller {
                CanvasView(model: canvas, controller: controller, showsGrid: session.showsGrid) { id, point in
                    guard let item = sections.lazy.flatMap(\.items).first(where: { $0.id == id }) else { return false }
                    controller.insert(item, at: point)
                    return true
                }
                .ignoresSafeArea()
            }

            VStack {
                BackgroundPicker(
                    background: Binding(get: { session.background }, set: { session.background = $0 }),
                    showsGrid: Binding(get: { session.showsGrid }, set: { session.showsGrid = $0 })
                )
                .padding(.top, 8)
                if let controller, controller.showsFind {
                    FindBar(controller: controller).padding(.top, 4)
                }
                Spacer()
                HStack(alignment: .bottom) {
                    if showsMinimap, let controller {
                        MinimapView(session: session, canvas: canvas, palette: controller.palette).padding(16)
                    }
                    Spacer()
                    ZoomControls(model: canvas).padding(16)
                }
                PageTabBar(session: session)
            }
        }
    }

    /// A click on a library item adds it in the middle of what is on screen.
    private func insertAtCenter(_ item: LibraryItem) {
        let rect = canvas.visibleDiagramRect
        // Successive clicks step down and to the right, so new items do not pile up on one spot.
        let step = CGFloat(centerInsertions % 6) * 40 / max(canvas.transform.scale, 0.01)
        centerInsertions += 1
        controller?.insert(item, at: CGPoint(x: rect.midX + step, y: rect.midY + step))
    }

    private func rename() {
        do {
            try store.rename(diagram, to: title)
        } catch {
            NSLog("Disegno: could not rename: \(error)")
        }
        title = diagram.title
    }

    // MARK: Export

    private func export(_ options: ExportOptions) {
        guard let session else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(options.format == .drawio ? "com.jgraph.drawio" : "") ?? UTType(filenameExtension: options.format.fileExtension)].compactMap { $0 }
        panel.nameFieldStringValue = "\(diagram.title).\(options.format.fileExtension)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try ExportService.export(
                session.file, pageID: session.currentPageID, selection: session.selection, palette: session.background, options: options
            )
            try data.write(to: url, options: .atomic)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Puts the selection (or the whole page) on the pasteboard as a PNG.
    private func copyAsImage() {
        guard let session else { return }
        do {
            let data = try ExportService.pngForCopy(session.file, pageID: session.currentPageID, selection: session.selection, palette: session.background)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(data, forType: .png)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: My Presets

    private func reloadSections() {
        sections = ShapeCatalog.sections(presets: builtInPresets, userPresets: presetStore.presets())
    }

    private func savePreset(named name: String) {
        do {
            _ = try controller?.saveSelectionAsPreset(named: name, in: presetStore)
            reloadSections()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func renamePreset(_ item: LibraryItem, to name: String) {
        do {
            try presetStore.rename(item.id, to: name)
            reloadSections()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deletePreset(_ item: LibraryItem) {
        do {
            try presetStore.delete(item.id)
            reloadSections()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func open() {
        builtInPresets = PresetLibrary.builtIn()
        reloadSections()
        title = diagram.title
        do {
            let opened = try DiagramSession(diagram: diagram, store: store)
            session = opened
            OpenSessions.shared.register(opened)
            opened.undoManager = undoManager
            let opening = CanvasController(session: opened, palette: opened.background)
            opening.apply(AppSettings.load())
            opening.onReveal = { [canvas] rect in canvas.reveal(rect) }
            controller = opening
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
            OpenSessions.shared.unregister(session)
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
