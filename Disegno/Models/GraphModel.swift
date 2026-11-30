import CoreGraphics

struct Geometry: Equatable, Sendable {
    var x: Double = 0
    var y: Double = 0
    var width: Double = 0
    var height: Double = 0
    var relative = false
    /// Edge waypoints (`<Array as="points">`).
    var points: [CGPoint] = []
    var sourcePoint: CGPoint?
    var targetPoint: CGPoint?
    var offset: CGPoint?
    var alternateBounds: CGRect?
}

enum CellKind: Equatable, Sendable {
    case root, layer, vertex, edge
    /// A cell with neither `vertex` nor `edge` set below a layer; kept as found.
    case other
}

enum CellValue: Equatable, Sendable {
    case text(String)
    /// An `<object>` / `<UserObject>` wrapper carrying custom data next to the label.
    case object(tag: String, label: String, attributes: [String: String])
}

struct Cell: Equatable, Sendable {
    var id: String
    var parent: String?
    var value: CellValue = .text("")
    var style = Style()
    var kind: CellKind
    var geometry: Geometry?
    var source: String?
    var target: String?
    var collapsed = false
    var visible = true
    var connectable = true
    /// Attributes this app does not know, kept for the round trip.
    var unknownAttributes: [String: String] = [:]
}

struct GraphModel: Equatable, Sendable {
    var cells: [String: Cell]
    var rootID: String
    /// Parent id → child ids in z-order (first = back).
    var childOrder: [String: [String]]
}

struct DiagramPage: Equatable, Sendable {
    var id: String
    var name: String
    var model: GraphModel
    /// `mxGraphModel` attributes (grid, page, background, …).
    var extraAttributes: [String: String] = [:]
    /// `<diagram>` attributes other than `id` and `name`.
    var diagramAttributes: [String: String] = [:]
}

struct DiagramFile: Equatable, Sendable {
    var pages: [DiagramPage]
    /// `mxfile` attributes except `compressed`, which follows the export option.
    var attributes: [String: String] = [:]
}

extension DiagramPage: Identifiable {}
