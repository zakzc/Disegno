import Foundation

/// The presets the user saved from the canvas: one `.drawio` snippet per preset in a local folder
/// (Application Support, never iCloud). The file name is the id; the page name is the title.
struct UserPresetStore {
    enum StoreError: Error, LocalizedError {
        case emptyName, unreadable, unknownPreset
        var errorDescription: String? {
            switch self {
            case .emptyName: "Give the preset a name."
            case .unreadable: "The selection could not be saved as a preset."
            case .unknownPreset: "That preset no longer exists."
            }
        }
    }

    let directory: URL

    /// `~/Library/Application Support/Disegno/Presets` (inside the sandbox container).
    static var standard: UserPresetStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return UserPresetStore(directory: base.appendingPathComponent("Disegno/Presets", isDirectory: true))
    }

    func presets() -> [Preset] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension == "drawio" && $0.lastPathComponent.hasPrefix("my-") }
            .compactMap(PresetLibrary.load)
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    @discardableResult
    func save(name: String, xml: String) throws -> Preset {
        let title = Self.cleanTitle(name)
        guard !title.isEmpty else { throw StoreError.emptyName }
        guard var file = try? DrawioReader.read(Data(xml.utf8)).file, !file.pages.isEmpty else { throw StoreError.unreadable }
        file.pages = [file.pages[0]]
        file.pages[0].name = title
        let data = try DrawioWriter.write(file, compressed: false)

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let slug = Self.slug(title)
        var id = "my-" + slug, number = 2
        while FileManager.default.fileExists(atPath: url(for: id).path) {
            id = "my-\(slug)-\(number)"
            number += 1
        }
        try data.write(to: url(for: id), options: .atomic)
        guard let preset = PresetLibrary.load(url(for: id)) else { throw StoreError.unreadable }
        return preset
    }

    func rename(_ id: String, to name: String) throws {
        let title = Self.cleanTitle(name)
        guard !title.isEmpty else { throw StoreError.emptyName }
        guard let file = fileURL(id), var read = try? DrawioReader.read(Data(contentsOf: file)).file, !read.pages.isEmpty else {
            throw StoreError.unknownPreset
        }
        read.pages[0].name = title
        try DrawioWriter.write(read, compressed: false).write(to: file, options: .atomic)
    }

    func delete(_ id: String) throws {
        guard let file = fileURL(id) else { throw StoreError.unknownPreset }
        try FileManager.default.removeItem(at: file)
    }

    // MARK: Private

    private func url(for id: String) -> URL { directory.appendingPathComponent(id + ".drawio") }

    /// The file for `id`, only if it is a preset file directly inside the folder.
    private func fileURL(_ id: String) -> URL? {
        guard id.hasPrefix("my-"), !id.contains("/"), !id.contains("..") else { return nil }
        let file = url(for: id)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    private static func cleanTitle(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
    }

    private static func slug(_ title: String) -> String {
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789")
        var result = ""
        for character in title.lowercased() {
            if allowed.contains(character) { result.append(character) } else if result.last != "-" { result.append("-") }
        }
        let trimmed = result.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return trimmed.isEmpty ? "preset" : trimmed
    }
}
