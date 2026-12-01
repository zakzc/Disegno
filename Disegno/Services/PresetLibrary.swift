import Foundation

/// A ready-made, styled item (post-it, card, frame…) kept as a small `.drawio` file.
struct Preset: Identifiable, Equatable, Sendable {
    /// The file name without extension, e.g. `preset-postit-yellow`.
    var id: String
    /// The name of the snippet's page.
    var title: String
    /// The whole `.drawio` text; it is inserted like a paste.
    var xml: String
    /// Frames sit behind the shapes dropped into them.
    var insertsBehind: Bool
}

enum PresetLibrary {
    /// The order the presets appear in; any other preset file follows alphabetically.
    private static let order = [
        "postit-yellow", "postit-pink", "postit-blue", "postit-green", "card", "kanban-card",
        "label", "callout", "banner", "quote", "frame",
    ]

    /// The presets that ship with the app (`Resources/presets/preset-*.drawio`).
    static func builtIn(in bundle: Bundle = .main) -> [Preset] {
        let urls = (bundle.urls(forResourcesWithExtension: "drawio", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("preset-") }
        let presets = urls.compactMap(load)
        func rank(_ preset: Preset) -> Int {
            order.firstIndex(of: String(preset.id.dropFirst("preset-".count))) ?? order.count
        }
        return presets.sorted { (rank($0), $0.id) < (rank($1), $1.id) }
    }

    static func load(_ url: URL) -> Preset? {
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8),
              let file = try? DrawioReader.read(data).file, let page = file.pages.first else { return nil }
        return Preset(
            id: url.deletingPathExtension().lastPathComponent, title: page.name, xml: text,
            insertsBehind: insertsBehind(page.model)
        )
    }

    /// An unfilled container (a frame) belongs behind what is put into it.
    static func insertsBehind(_ model: GraphModel) -> Bool {
        for layer in model.childOrder[model.rootID] ?? [] {
            for id in model.childOrder[layer] ?? [] {
                guard let style = model.cells[id]?.style else { continue }
                if style.flag("container") && style["fillColor"] == "none" { return true }
            }
        }
        return false
    }
}
