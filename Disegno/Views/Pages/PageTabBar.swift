import SwiftUI

/// The page tabs along the bottom of the editor, as in draw.io.
struct PageTabBar: View {
    let session: DiagramSession

    @State private var renamingID: String?
    @State private var newName = ""

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(session.file.pages) { page in tab(page) }
                }
                .padding(.horizontal, 6)
            }
            Divider().frame(height: 18)
            Button("Add Page", systemImage: "plus") { session.addPage() }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .padding(.horizontal, 10)
                .help("Add Page")
        }
        .frame(height: 30)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        .alert("Rename Page", isPresented: Binding(get: { renamingID != nil }, set: { if !$0 { renamingID = nil } })) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { if let id = renamingID { session.renamePage(id, to: newName) } }
        }
    }

    private func tab(_ page: DiagramPage) -> some View {
        let isSelected = page.id == session.currentPageID
        let index = session.file.pages.firstIndex { $0.id == page.id } ?? 0
        let count = session.file.pages.count
        return Button {
            session.select(page: page.id)
        } label: {
            Text(page.name)
                .font(.callout.weight(isSelected ? .semibold : .regular))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(isSelected ? Color.accentColor.opacity(0.18) : .clear, in: .rect(cornerRadius: 6))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .contextMenu {
            Button("Rename…") {
                newName = page.name
                renamingID = page.id
            }
            Button("Duplicate") { session.duplicatePage(page.id) }
            Divider()
            Button("Move Left") { session.movePage(page.id, to: index - 1) }.disabled(index == 0)
            Button("Move Right") { session.movePage(page.id, to: index + 1) }.disabled(index >= count - 1)
            Divider()
            Button("Delete", role: .destructive) { session.deletePage(page.id) }.disabled(count <= 1)
        }
    }
}
