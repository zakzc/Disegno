import CoreGraphics
import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct AccessibilityTests {
    private func make() throws -> (CanvasController, DiagramSession) {
        let xml = """
        <mxfile><diagram id="p" name="P"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="A" value="Start" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="B" value="&lt;b&gt;Step&lt;/b&gt;" style="ellipse;html=1;" vertex="1" parent="1"><mxGeometry x="200" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="E" edge="1" parent="1" source="A" target="B"><mxGeometry relative="1" as="geometry"/></mxCell>
        <mxCell id="C" style="rhombus;" vertex="1" parent="1"><mxGeometry x="400" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="H" value="Hidden" vertex="1" parent="1" visible="0"><mxGeometry x="600" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="L" value="Locked" style="locked=1;" vertex="1" parent="1"><mxGeometry x="800" y="0" width="100" height="50" as="geometry"/></mxCell>
        </root></mxGraphModel></diagram></mxfile>
        """
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let store = DiagramStore(context: ModelContext(container))
        let session = try DiagramSession(diagram: try store.create(title: "T", file: try DrawioReader.read(Data(xml.utf8)).file), store: store, debounce: .seconds(60))
        return (CanvasController(session: session, palette: .light), session)
    }

    // MARK: Descriptions

    @Test func aShapeIsDescribedWithItsLabelAndConnections() throws {
        let (_, s) = try make()
        let model = s.currentPage.model
        #expect(AccessibilityDescriber.describe("A", in: model) == "Rectangle, Start, connected to Step")
        #expect(AccessibilityDescriber.describe("B", in: model) == "Ellipse, Step, connected to Start")
    }

    @Test func aShapeWithoutLabelOrConnectionsIsJustItsKind() throws {
        let (_, s) = try make()
        #expect(AccessibilityDescriber.describe("C", in: s.currentPage.model) == "Diamond")
    }

    @Test func aConnectorNamesBothEnds() throws {
        let (_, s) = try make()
        #expect(AccessibilityDescriber.describe("E", in: s.currentPage.model) == "Connector from Start to Step")
    }

    @Test func anUnknownIdHasNoDescription() throws {
        let (_, s) = try make()
        #expect(AccessibilityDescriber.describe("nope", in: s.currentPage.model) == nil)
    }

    @Test func elementsListEveryVisibleCellWithItsFrame() throws {
        let (_, s) = try make()
        let items = AccessibilityDescriber.elements(in: DiagramRenderer(page: s.currentPage, palette: .light))
        #expect(items.map(\.id) == ["A", "B", "E", "C", "L"])
        #expect(items.first { $0.id == "A" }?.frame == CGRect(x: 0, y: 0, width: 100, height: 50))
        #expect(items.first { $0.id == "E" }?.frame.isEmpty == false)
    }

    // MARK: Tab cycling

    @Test func tabWalksThroughTheCellsAndWraps() throws {
        let (c, s) = try make()
        var seen: [String] = []
        for _ in 0..<5 {
            #expect(c.keyDown(.tab, modifiers: []))
            seen.append(s.selection.first ?? "")
        }
        #expect(seen == ["A", "B", "E", "C", "A"])   // hidden and locked cells are skipped
    }

    @Test func shiftTabWalksBackwardsFromTheEnd() throws {
        let (c, s) = try make()
        _ = c.keyDown(.tab, modifiers: .shift)
        #expect(s.selection == ["C"])
        _ = c.keyDown(.tab, modifiers: .shift)
        #expect(s.selection == ["E"])
    }

    @Test func tabIsLeftAloneOnAnEmptyDiagram() throws {
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let store = DiagramStore(context: ModelContext(container))
        let session = try DiagramSession(diagram: try store.create(), store: store, debounce: .seconds(60))
        #expect(!CanvasController(session: session, palette: .light).keyDown(.tab, modifiers: []))
    }

    @Test func tabRevealsTheCell() throws {
        let (c, _) = try make()
        var revealed: [CGRect] = []
        c.onReveal = { revealed.append($0) }
        _ = c.keyDown(.tab, modifiers: [])
        #expect(revealed == [CGRect(x: 0, y: 0, width: 100, height: 50)])
    }
}
