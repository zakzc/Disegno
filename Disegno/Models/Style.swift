/// A draw.io style string (`key=value;key=value;`) that keeps order and unknown keys.
struct Style: Equatable, Sendable {
    struct Entry: Equatable, Sendable {
        var key: String
        /// `nil` for a bare token such as `whiteSpace;`.
        var value: String?
    }

    /// The first bare token (`ellipse;`, `rhombus;`), if the style starts with one.
    var baseName: String?
    var entries: [Entry]

    init(baseName: String? = nil, entries: [Entry] = []) {
        self.baseName = baseName
        self.entries = entries
    }

    init(_ text: String) {
        var baseName: String?
        var entries: [Entry] = []
        for token in text.split(separator: ";", omittingEmptySubsequences: true) {
            if let equals = token.firstIndex(of: "=") {
                let key = String(token[..<equals])
                let value = String(token[token.index(after: equals)...])
                entries.append(Entry(key: key, value: value))
            } else if baseName == nil && entries.isEmpty {
                baseName = String(token)
            } else {
                entries.append(Entry(key: String(token), value: nil))
            }
        }
        self.init(baseName: baseName, entries: entries)
    }

    func serialized() -> String {
        var parts: [String] = []
        if let baseName { parts.append(baseName) }
        for entry in entries {
            if let value = entry.value {
                parts.append("\(entry.key)=\(value)")
            } else {
                parts.append(entry.key)
            }
        }
        return parts.map { $0 + ";" }.joined()
    }

    /// The value of `key`; the last duplicate wins, as in mxGraph.
    subscript(key: String) -> String? {
        get { entries.last { $0.key == key && $0.value != nil }?.value }
        set {
            guard let newValue else {
                entries.removeAll { $0.key == key }
                return
            }
            if let index = entries.lastIndex(where: { $0.key == key && $0.value != nil }) {
                entries[index].value = newValue
            } else {
                entries.append(Entry(key: key, value: newValue))
            }
        }
    }
}
