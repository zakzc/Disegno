import SwiftUI

/// The Find field (⌘F): type to select the first match, Return for the next, Esc to close.
struct FindBar: View {
    let controller: CanvasController
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Find", text: Binding(get: { controller.findQuery }, set: { controller.setFind($0) }))
                .textFieldStyle(.plain)
                .frame(width: 180)
                .focused($focused)
                .onSubmit { controller.findNext() }
                .onExitCommand { controller.closeFind() }
                .accessibilityIdentifier("findField")
            Text(status)
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
            Button("Previous Match", systemImage: "chevron.up") { controller.findPrevious() }
                .disabled(controller.findMatches.count < 2)
            Button("Next Match", systemImage: "chevron.down") { controller.findNext() }
                .disabled(controller.findMatches.count < 2)
            Button("Close Find", systemImage: "xmark") { controller.closeFind() }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .floatingGlass()
        .onAppear { focused = true }
    }

    private var status: String {
        if controller.findQuery.isEmpty { return "" }
        guard let index = controller.findIndex else { return "No matches" }
        return "\(index + 1) of \(controller.findMatches.count)"
    }
}
