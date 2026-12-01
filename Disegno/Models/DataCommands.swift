import Foundation

/// One custom property of a cell (`<object owner="ops">`).
struct DataProperty: Equatable, Identifiable, Sendable {
    var id = UUID()
    var key: String
    var value: String

    init(key: String, value: String) {
        self.key = key
        self.value = value
    }

    /// Equal when name and value are equal; the row identity is for the editor only.
    static func == (lhs: DataProperty, rhs: DataProperty) -> Bool { lhs.key == rhs.key && lhs.value == rhs.value }
}

/// Edit Data…: custom properties on a cell, stored as attributes of its `<object>` wrapper.
enum DataCommands {
    /// Names the wrapper already uses, or that XML reserves.
    private static let reserved: Set<String> = ["id", "label", "xmlns"]

    /// Whether `name` can be written as an XML attribute and does not clash with the wrapper's own.
    static func isValidName(_ name: String) -> Bool {
        guard !reserved.contains(name), let first = name.unicodeScalars.first,
              first == "_" || (first.isASCII && first.properties.isAlphabetic) else { return false }
        return name.unicodeScalars.allSatisfy { $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || $0 == "_" || $0 == "-" || $0 == ".") }
            && !name.lowercased().hasPrefix("xml")
    }

    /// The value for a cell holding `properties`: an `<object>` when there are any, a plain label when there are none.
    /// Invalid names are dropped, and for a repeated name the last value wins.
    static func setProperties(_ properties: [DataProperty], for id: String, label: String, tag: String) -> ModelOperation {
        var attributes: [String: String] = [:]
        for property in properties where isValidName(property.key) { attributes[property.key] = property.value }
        return .setValue(id, attributes.isEmpty ? .text(label) : .object(tag: tag, label: label, attributes: attributes))
    }

    static func properties(of cell: Cell) -> [DataProperty] {
        guard case .object(_, _, let attributes) = cell.value else { return [] }
        return attributes.keys.sorted().map { DataProperty(key: $0, value: attributes[$0] ?? "") }
    }
}
