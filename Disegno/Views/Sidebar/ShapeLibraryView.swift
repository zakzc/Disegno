import SwiftUI

/// Renders and remembers the small pictures of library items, per canvas palette.
@MainActor
final class LibraryThumbnails {
    static let shared = LibraryThumbnails()
    private var images: [String: NSImage] = [:]

    func image(for item: LibraryItem, palette: CanvasBackground) -> NSImage? {
        let key = "\(item.id)|\(palette.rawValue)"
        if let cached = images[key] { return cached }
        guard let file = try? DrawioReader.read(Data(item.xml.utf8)).file,
              let data = ThumbnailService.png(for: file, palette: palette, fitting: CGSize(width: 176, height: 132)),
              let image = NSImage(data: data) else { return nil }
        images[key] = image
        return image
    }
}

/// The left sidebar: shapes and presets in collapsible sections, with search. Click an item to put it in
/// the middle of the view, or drag it onto the canvas.
struct ShapeLibraryView: View {
    static let dragPrefix = "disegno-item:"

    let sections: [LibrarySection]
    let palette: CanvasBackground
    let onInsert: (LibraryItem) -> Void
    var onRenamePreset: (LibraryItem, String) -> Void = { _, _ in }
    var onDeletePreset: (LibraryItem) -> Void = { _ in }

    @State private var search = ""
    @State private var collapsed: Set<String> = []
    @State private var renaming: LibraryItem?
    @State private var newName = ""
    @State private var deleting: LibraryItem?

    private var results: [LibraryItem] { ShapeCatalog.search(search, in: sections) }
    private var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search shapes", text: $search)
                .textFieldStyle(.roundedBorder)
                .padding(10)
                .accessibilityLabel("Search shapes")
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if isSearching {
                        if results.isEmpty {
                            Text("No shapes match “\(search)”").foregroundStyle(.secondary).padding()
                        } else {
                            grid(results)
                        }
                    } else {
                        ForEach(sections) { section in
                            DisclosureGroup(isExpanded: Binding(
                                get: { !collapsed.contains(section.id) },
                                set: { if $0 { collapsed.remove(section.id) } else { collapsed.insert(section.id) } }
                            )) {
                                grid(section.items)
                            } label: {
                                Text(section.title).font(.headline)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .frame(width: 260)
        .background(.background)
        .alert("Rename Preset", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Rename") { if let item = renaming { onRenamePreset(item, newName) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog(
            "Delete “\(deleting?.title ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete Preset", role: .destructive) { if let item = deleting { onDeletePreset(item) }; deleting = nil }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: { Text("This can't be undone.") }
    }

    private func grid(_ items: [LibraryItem]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
            ForEach(items) { item in
                LibraryItemCell(item: item, palette: palette, onInsert: onInsert)
                    .contextMenu {
                        if item.id.hasPrefix("my-") {
                            Button("Rename…") { newName = item.title; renaming = item }
                            Button("Delete…", role: .destructive) { deleting = item }
                        }
                    }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct LibraryItemCell: View {
    let item: LibraryItem
    let palette: CanvasBackground
    let onInsert: (LibraryItem) -> Void

    var body: some View {
        Button { onInsert(item) } label: {
            VStack(spacing: 3) {
                thumbnail
                    .frame(width: 72, height: 54)
                    .background(Color(hex: palette.backgroundHex), in: .rect(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
                Text(item.title).font(.caption2).lineLimit(1).frame(maxWidth: 72)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .draggable(ShapeLibraryView.dragPrefix + item.id) {
            thumbnail.frame(width: 72, height: 54)
        }
        .help(item.title)
        .accessibilityLabel(item.title)
        .accessibilityHint("Click to add to the middle of the view, or drag onto the canvas")
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let image = LibraryThumbnails.shared.image(for: item, palette: palette) {
            Image(nsImage: image).resizable().scaledToFit().padding(2)
        } else {
            Image(systemName: "questionmark.square.dashed").foregroundStyle(.secondary)
        }
    }
}
