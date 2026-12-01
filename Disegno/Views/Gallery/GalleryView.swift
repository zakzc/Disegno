import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// The home screen: all diagrams, favorites and Recently Deleted, as cards or a list.
struct GalleryView: View {
    let store: DiagramStore
    @Binding var openDiagram: Diagram?
    let importURLs: ([URL]) -> Void

    @Query private var diagrams: [Diagram]

    @State private var section = DiagramLibrary.Section.all
    @State private var search = ""
    @State private var sort = DiagramLibrary.Sort.modified
    @State private var showsList = false
    @State private var isImporting = false
    @State private var showsNewSheet = false
    @State private var renaming: Diagram?
    @State private var newName = ""
    @State private var deleting: Diagram?
    @State private var confirmEmptyTrash = false
    @State private var errorMessage: String?

    private static let importTypes: [UTType] = [UTType("com.jgraph.drawio"), .xml, .svg, .png].compactMap { $0 }

    private var shown: [Diagram] {
        DiagramLibrary.items(diagrams, section: section, search: search, sort: sort)
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $section) {
                Label("All Diagrams", systemImage: "square.grid.2x2").tag(DiagramLibrary.Section.all)
                Label("Favorites", systemImage: "star").tag(DiagramLibrary.Section.favorites)
                Label("Recently Deleted", systemImage: "trash").tag(DiagramLibrary.Section.recentlyDeleted)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            detail
                .navigationTitle(title)
                .searchable(text: $search, prompt: "Search titles and labels")
                .toolbar { toolbar }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: Self.importTypes, allowsMultipleSelection: true) { outcome in
            switch outcome {
            case .success(let urls): importURLs(urls)
            case .failure(let error): errorMessage = error.localizedDescription
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            importURLs(urls)
            return !urls.isEmpty
        }
        .sheet(isPresented: $showsNewSheet) {
            NewDiagramSheet(palette: .systemDefault) { choice in
                showsNewSheet = false
                create(choice)
            } onCancel: { showsNewSheet = false }
        }
        .focusedSceneValue(\.newDiagramAction, { newDiagram() })
        .focusedSceneValue(\.importAction, { isImporting = true })
        .alert("Rename Diagram", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { if let renaming { perform { try store.rename(renaming, to: newName) } } }
        }
        .confirmationDialog(
            "Delete “\(deleting?.title ?? "")” permanently?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete Permanently", role: .destructive) { if let deleting { perform { try store.deletePermanently(deleting) } } }
        } message: { Text("This can't be undone.") }
        .confirmationDialog("Delete all diagrams in Recently Deleted?", isPresented: $confirmEmptyTrash, titleVisibility: .visible) {
            Button("Delete All", role: .destructive) { perform { try store.emptyTrash() } }
        } message: { Text("This can't be undone.") }
        .alert("Something went wrong", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(errorMessage ?? "") }
    }

    private var title: String {
        switch section {
        case .all: "All Diagrams"
        case .favorites: "Favorites"
        case .recentlyDeleted: "Recently Deleted"
        }
    }

    // MARK: Content

    @ViewBuilder
    private var detail: some View {
        if shown.isEmpty {
            emptyState
        } else if showsList {
            List(shown) { diagram in
                HStack {
                    Image(systemName: diagram.isFavorite ? "star.fill" : "doc").foregroundStyle(diagram.isFavorite ? .yellow : .secondary)
                    Text(diagram.title)
                    Spacer()
                    Text(diagram.modifiedAt, format: .relative(presentation: .named)).foregroundStyle(.secondary)
                }
                .contentShape(.rect)
                .onTapGesture(count: 2) { open(diagram) }
                .contextMenu { menu(for: diagram) }
            }
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 20)], spacing: 24) {
                    ForEach(shown) { diagram in
                        DiagramCard(diagram: diagram)
                            .onTapGesture(count: 2) { open(diagram) }
                            .contextMenu { menu(for: diagram) }
                    }
                }
                .padding(24)
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !search.trimmingCharacters(in: .whitespaces).isEmpty {
            ContentUnavailableView.search(text: search)
        } else {
            switch section {
            case .all:
                ContentUnavailableView {
                    Label("Create your first diagram", systemImage: "square.on.square.dashed")
                } description: {
                    Text("Start from a blank canvas or import a .drawio file.")
                } actions: {
                    Button("New Diagram") { newDiagram() }.buttonStyle(.borderedProminent)
                    Button("Import…") { isImporting = true }
                }
            case .favorites:
                ContentUnavailableView("No favorites yet", systemImage: "star", description: Text("Mark a diagram as favorite from its context menu."))
            case .recentlyDeleted:
                ContentUnavailableView("Nothing here", systemImage: "trash", description: Text("Deleted diagrams stay here for 30 days."))
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup {
            Picker("Layout", selection: $showsList) {
                Label("Cards", systemImage: "square.grid.2x2").tag(false)
                Label("List", systemImage: "list.bullet").tag(true)
            }
            .pickerStyle(.segmented)
            Menu("Sort", systemImage: "arrow.up.arrow.down") {
                Picker("Sort by", selection: $sort) {
                    Text("Date Modified").tag(DiagramLibrary.Sort.modified)
                    Text("Date Created").tag(DiagramLibrary.Sort.created)
                    Text("Name").tag(DiagramLibrary.Sort.name)
                }
            }
            if section == .recentlyDeleted {
                Button("Delete All", systemImage: "trash") { confirmEmptyTrash = true }
                    .disabled(shown.isEmpty)
            } else {
                Button("Import", systemImage: "square.and.arrow.down") { isImporting = true }
                    .help("Import… (⌘O)")
                Button("New Diagram", systemImage: "plus") { newDiagram() }
                    .help("New Diagram (⌘N)")
            }
        }
    }

    @ViewBuilder
    private func menu(for diagram: Diagram) -> some View {
        if diagram.isInTrash {
            Button("Restore") { perform { try store.restore(diagram) } }
            Button("Delete Permanently…", role: .destructive) { deleting = diagram }
        } else {
            Button("Open") { open(diagram) }
            Button("Rename…") {
                newName = diagram.title
                renaming = diagram
            }
            Button("Duplicate") { perform { try store.duplicate(diagram) } }
            Button(diagram.isFavorite ? "Remove from Favorites" : "Add to Favorites") { perform { try store.toggleFavorite(diagram) } }
            Divider()
            Button("Delete", role: .destructive) { perform { try store.moveToTrash(diagram) } }
        }
    }

    // MARK: Actions

    private func open(_ diagram: Diagram) {
        guard !diagram.isInTrash else { return }
        openDiagram = diagram
    }

    private func newDiagram() {
        showsNewSheet = true
    }

    private func create(_ choice: NewDiagramChoice) {
        perform {
            switch choice {
            case .blank:
                openDiagram = try store.createBlank(settings: AppSettings.load(), systemPalette: .systemDefault)
            case .template(let template):
                openDiagram = try store.create(title: template.title, file: template.file, background: AppSettings.load().defaultPalette ?? .systemDefault)
            }
        }
    }

    /// Runs a library change and shows the error if it fails.
    private func perform(_ action: () throws -> some Any) {
        do {
            _ = try action()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
