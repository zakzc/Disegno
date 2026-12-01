import Foundation

/// One entry of the shape sidebar. Everything is a small draw.io XML snippet, so inserting an item is
/// the same code as pasting.
struct LibraryItem: Identifiable, Equatable, Sendable {
    enum Kind: Sendable { case shape, edge, preset }

    var id: String
    var title: String
    var keywords: [String] = []
    var kind: Kind
    var xml: String
    var insertsBehind = false
}

struct LibrarySection: Identifiable, Equatable, Sendable {
    var title: String
    var items: [LibraryItem]
    var id: String { title }
}

enum ShapeCatalog {
    static func sections(presets: [Preset] = PresetLibrary.builtIn(), userPresets: [Preset] = []) -> [LibrarySection] {
        let mine = userPresets.isEmpty ? [] : [LibrarySection(title: "My Presets", items: userPresets.map {
            LibraryItem(id: $0.id, title: $0.title, keywords: ["preset", "mine"], kind: .preset, xml: $0.xml, insertsBehind: $0.insertsBehind)
        })]
        return mine + [
            LibrarySection(title: "General", items: general),
            LibrarySection(title: "Notes & Cards", items: presets.map {
                LibraryItem(id: $0.id, title: $0.title, keywords: ["preset", "note", "card"], kind: .preset, xml: $0.xml, insertsBehind: $0.insertsBehind)
            }),
            LibrarySection(title: "Flowchart", items: flowchart),
            LibrarySection(title: "Basic", items: basic),
            LibrarySection(title: "Arrows", items: arrows),
            LibrarySection(title: "UML", items: uml),
            LibrarySection(title: "Entity Relation", items: entityRelation),
            LibrarySection(title: "Misc", items: misc),
        ]
    }

    /// Items whose title or keywords contain `query` (ignoring case); everything for an empty query.
    static func search(_ query: String, in sections: [LibrarySection]) -> [LibraryItem] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = sections.flatMap(\.items)
        guard !text.isEmpty else { return all }
        return all.filter { item in
            item.title.localizedCaseInsensitiveContains(text) || item.keywords.contains { $0.localizedCaseInsensitiveContains(text) }
        }
    }

    // MARK: Snippet builders

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "\n", with: "&#xa;")
    }

    private static func vertex(_ id: String, _ value: String, _ style: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double, parent: String = "1") -> String {
        #"<mxCell id="\#(id)" value="\#(escape(value))" style="\#(escape(style))" vertex="1" parent="\#(parent)"><mxGeometry x="\#(x)" y="\#(y)" width="\#(w)" height="\#(h)" as="geometry"/></mxCell>"#
    }

    private static func edge(_ id: String, _ style: String, from: (Double, Double), to: (Double, Double)) -> String {
        #"<mxCell id="\#(id)" style="\#(escape(style))" edge="1" parent="1"><mxGeometry relative="1" as="geometry"><mxPoint x="\#(from.0)" y="\#(from.1)" as="sourcePoint"/><mxPoint x="\#(to.0)" y="\#(to.1)" as="targetPoint"/></mxGeometry></mxCell>"#
    }

    private static func snippet(_ cells: [String]) -> String {
        #"<mxGraphModel page="0"><root><mxCell id="0"/><mxCell id="1" parent="0"/>"# + cells.joined() + "</root></mxGraphModel>"
    }

    private static func shape(_ id: String, _ title: String, _ keywords: [String], _ style: String, _ w: Double, _ h: Double, text: String = "") -> LibraryItem {
        LibraryItem(id: id, title: title, keywords: keywords, kind: .shape, xml: snippet([vertex("2", text, style, 0, 0, w, h)]))
    }

    private static func arrow(_ id: String, _ title: String, _ keywords: [String], _ style: String) -> LibraryItem {
        LibraryItem(id: id, title: title, keywords: keywords, kind: .edge, xml: snippet([edge("2", style, from: (0, 0), to: (100, 0))]))
    }

    private static func group(_ id: String, _ title: String, _ keywords: [String], _ cells: [String]) -> LibraryItem {
        LibraryItem(id: id, title: title, keywords: keywords, kind: .shape, xml: snippet(cells))
    }

    // MARK: Sections

    private static let box = "whiteSpace=wrap;html=1;"
    private static let textStyle = "text;html=1;strokeColor=none;fillColor=none;align=center;verticalAlign=middle;whiteSpace=wrap;overflow=hidden;"
    private static let classStyle = "swimlane;fontStyle=1;align=center;verticalAlign=top;startSize=26;whiteSpace=wrap;html=1;"
    private static let memberStyle = "text;strokeColor=none;fillColor=none;align=left;verticalAlign=top;spacingLeft=4;spacingRight=4;overflow=hidden;whiteSpace=wrap;html=1;"

    private static let general: [LibraryItem] = [
        shape("g-rectangle", "Rectangle", ["box", "square", "process"], "rounded=0;\(box)", 120, 60),
        shape("g-rounded", "Rounded Rectangle", ["box", "rounded"], "rounded=1;\(box)", 120, 60),
        shape("g-square", "Square", ["box"], "rounded=0;\(box)aspect=fixed;", 80, 80),
        shape("g-circle", "Circle", ["round", "ellipse"], "ellipse;\(box)aspect=fixed;", 80, 80),
        shape("g-ellipse", "Ellipse", ["oval", "round"], "ellipse;\(box)", 120, 80),
        shape("g-diamond", "Diamond", ["rhombus", "decision"], "rhombus;\(box)", 100, 100),
        shape("g-triangle", "Triangle", ["pyramid"], "triangle;\(box)", 80, 80),
        shape("g-hexagon", "Hexagon", ["preparation"], "shape=hexagon;perimeter=hexagonPerimeter2;\(box)size=0.25;", 120, 80),
        shape("g-parallelogram", "Parallelogram", ["data", "input"], "shape=parallelogram;perimeter=parallelogramPerimeter;\(box)size=0.25;", 120, 60),
        shape("g-trapezoid", "Trapezoid", ["manual"], "shape=trapezoid;perimeter=trapezoidPerimeter;\(box)size=0.2;", 120, 60),
        shape("g-cylinder", "Cylinder", ["database", "storage"], "shape=cylinder3;\(box)boundedLbl=1;backgroundOutline=1;size=15;", 60, 80),
        shape("g-cloud", "Cloud", ["internet"], "ellipse;shape=cloud;\(box)", 120, 80),
        shape("g-actor", "Actor", ["person", "user", "stick figure"], "shape=umlActor;verticalLabelPosition=bottom;verticalAlign=top;html=1;", 30, 60, text: "Actor"),
        shape("g-text", "Text", ["label", "caption"], textStyle, 120, 30, text: "Text"),
        shape("g-note", "Note", ["folded corner", "sticky"], "shape=note;\(box)backgroundOutline=1;darkOpacity=0.05;", 80, 100),
        shape("g-card", "Card", ["snipped corner"], "shape=card;\(box)", 80, 100),
        shape("g-callout", "Callout", ["speech", "bubble"], "shape=callout;\(box)", 120, 80),
        shape("g-document", "Document", ["page", "paper"], "shape=document;\(box)boundedLbl=1;", 120, 80),
        shape("g-process", "Process", ["predefined", "subroutine"], "shape=process;\(box)backgroundOutline=1;", 120, 60),
        shape("g-step", "Step", ["chevron"], "shape=step;perimeter=stepPerimeter;\(box)fixedSize=1;", 120, 60),
        shape("g-swimlane", "Swimlane", ["lane", "container", "pool"], "swimlane;\(box)startSize=23;", 200, 140, text: "Swimlane"),
        shape("g-container", "Container", ["group", "frame", "box"], "rounded=0;\(box)container=1;collapsible=0;verticalAlign=top;", 200, 140, text: "Container"),
    ]

    private static let flowchart: [LibraryItem] = [
        shape("f-process", "Process", ["step", "action"], "rounded=0;\(box)", 120, 60),
        shape("f-decision", "Decision", ["if", "branch", "rhombus"], "rhombus;\(box)", 120, 80),
        shape("f-terminator", "Terminator", ["start", "end", "stadium"], "rounded=1;arcSize=50;\(box)", 120, 50),
        shape("f-data", "Data", ["input", "output", "parallelogram"], "shape=parallelogram;perimeter=parallelogramPerimeter;\(box)size=0.25;", 120, 60),
        shape("f-document", "Document", ["report"], "shape=document;\(box)boundedLbl=1;", 120, 80),
        shape("f-predefined", "Predefined Process", ["subroutine"], "shape=process;\(box)backgroundOutline=1;", 120, 60),
        shape("f-database", "Database", ["storage", "cylinder"], "shape=cylinder3;\(box)boundedLbl=1;backgroundOutline=1;size=15;", 60, 80),
        shape("f-connector", "Connector", ["circle", "junction"], "ellipse;\(box)aspect=fixed;", 40, 40),
        shape("f-manual", "Manual Operation", ["trapezoid"], "shape=trapezoid;perimeter=trapezoidPerimeter;\(box)fixedSize=1;flipV=1;", 120, 60),
        shape("f-preparation", "Preparation", ["hexagon"], "shape=hexagon;perimeter=hexagonPerimeter2;\(box)size=0.25;", 120, 80),
    ]

    private static let basic: [LibraryItem] = [
        shape("b-square", "Square", [], "rounded=0;\(box)aspect=fixed;", 80, 80),
        shape("b-circle", "Circle", [], "ellipse;\(box)aspect=fixed;", 80, 80),
        shape("b-ellipse", "Ellipse", [], "ellipse;\(box)", 120, 80),
        shape("b-triangle-up", "Triangle Up", ["pyramid"], "triangle;\(box)direction=north;", 80, 80),
        shape("b-triangle-right", "Triangle Right", [], "triangle;\(box)", 80, 80),
        shape("b-diamond", "Diamond", ["rhombus"], "rhombus;\(box)", 100, 100),
        shape("b-hexagon", "Hexagon", [], "shape=hexagon;perimeter=hexagonPerimeter2;\(box)size=0.25;", 120, 80),
        shape("b-parallelogram", "Parallelogram", [], "shape=parallelogram;perimeter=parallelogramPerimeter;\(box)size=0.25;", 120, 60),
        shape("b-trapezoid", "Trapezoid", [], "shape=trapezoid;perimeter=trapezoidPerimeter;\(box)size=0.2;", 120, 60),
    ]

    private static let arrows: [LibraryItem] = [
        arrow("a-arrow", "Arrow", ["line", "connector"], "endArrow=classic;html=1;"),
        arrow("a-line", "Line", ["connector", "plain"], "endArrow=none;html=1;"),
        arrow("a-dashed", "Dashed Arrow", ["line"], "endArrow=classic;html=1;dashed=1;"),
        arrow("a-double", "Bidirectional Arrow", ["both", "two way"], "startArrow=classic;endArrow=classic;html=1;"),
        arrow("a-open", "Open Arrow", ["line"], "endArrow=open;html=1;"),
        arrow("a-curved", "Curved Arrow", ["curve"], "curved=1;endArrow=classic;html=1;"),
        arrow("a-orthogonal", "Orthogonal Arrow", ["elbow", "right angle"], "edgeStyle=orthogonalEdgeStyle;rounded=0;endArrow=classic;html=1;"),
        shape("a-block", "Block Arrow", ["right arrow", "fat"], "shape=singleArrow;\(box)", 120, 60),
    ]

    private static let uml: [LibraryItem] = [
        group("u-class", "Class", ["object", "type"], [
            vertex("2", "Class", classStyle, 0, 0, 160, 86),
            vertex("3", "+ field: type", memberStyle, 0, 26, 160, 26, parent: "2"),
            vertex("4", "", "line;strokeColor=inherit;fillColor=none;html=1;", 0, 52, 160, 8, parent: "2"),
            vertex("5", "+ method(type): type", memberStyle, 0, 60, 160, 26, parent: "2"),
        ]),
        group("u-interface", "Interface", ["protocol"], [
            vertex("2", "«interface»\nInterface", classStyle.replacingOccurrences(of: "startSize=26", with: "startSize=40"), 0, 0, 160, 100),
            vertex("3", "+ method(type): type", memberStyle, 0, 40, 160, 26, parent: "2"),
        ]),
        shape("u-actor", "Actor", ["person", "user"], "shape=umlActor;verticalLabelPosition=bottom;verticalAlign=top;html=1;", 30, 60, text: "Actor"),
        shape("u-note", "Note", ["comment"], "shape=note;\(box)backgroundOutline=1;darkOpacity=0.05;", 100, 60, text: "Note"),
        group("u-package", "Package", ["namespace", "module"], [
            vertex("2", "", "rounded=0;\(box)", 0, 0, 60, 20),
            vertex("3", "Package", "rounded=0;\(box)verticalAlign=top;", 0, 20, 160, 100),
        ]),
        group("u-lifeline", "Lifeline", ["sequence"], [
            vertex("2", "Lifeline", "rounded=0;\(box)", 0, 0, 100, 40),
            edge("3", "endArrow=none;dashed=1;html=1;", from: (50, 40), to: (50, 240)),
        ]),
    ]

    private static let entityRelation: [LibraryItem] = [
        group("e-entity", "Entity", ["table", "database"], [
            vertex("2", "Entity", "swimlane;fontStyle=1;startSize=30;\(box)", 0, 0, 160, 90),
            vertex("3", "PK  id", "shape=partialRectangle;fillColor=none;top=0;left=0;bottom=1;right=0;align=left;spacingLeft=6;\(box)", 0, 30, 160, 30, parent: "2"),
            vertex("4", "name", "shape=partialRectangle;fillColor=none;top=0;left=0;bottom=0;right=0;align=left;spacingLeft=6;\(box)", 0, 60, 160, 30, parent: "2"),
        ]),
        shape("e-attribute", "Attribute", ["field", "oval"], "ellipse;\(box)", 100, 40, text: "attribute"),
        shape("e-relationship", "Relationship", ["rhombus", "link"], "rhombus;\(box)", 120, 70, text: "relationship"),
    ]

    private static let misc: [LibraryItem] = [
        shape("m-cloud", "Cloud", ["internet"], "ellipse;shape=cloud;\(box)", 120, 80),
        shape("m-callout", "Callout", ["speech", "bubble"], "shape=callout;\(box)", 120, 80),
        shape("m-note", "Note", ["sticky"], "shape=note;\(box)backgroundOutline=1;darkOpacity=0.05;", 80, 100),
        shape("m-card", "Card", [], "shape=card;\(box)", 80, 100),
        shape("m-step", "Step", ["chevron"], "shape=step;perimeter=stepPerimeter;\(box)fixedSize=1;", 120, 60),
        shape("m-line", "Divider", ["line", "rule"], "line;strokeWidth=2;html=1;", 160, 10),
    ]
}
