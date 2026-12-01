import CoreGraphics
import Foundation
import SwiftData
import Testing
@testable import Disegno

@MainActor
struct FindTests {
    private func make() throws -> (CanvasController, DiagramSession) {
        let xml = """
        <mxfile><diagram id="p" name="P"><mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>
        <mxCell id="A" value="Start here" vertex="1" parent="1"><mxGeometry x="0" y="0" width="100" height="50" as="geometry"/></mxCell>
        <mxCell id="B" value="&lt;b&gt;Next&lt;/b&gt; step" style="html=1;" vertex="1" parent="1"><mxGeometry x="200" y="0" width="100" height="50" as="geometry"/></mxCell>
        <object id="C" label="Third START" owner="Ana" tooltip="x"><mxCell vertex="1" parent="1"><mxGeometry x="400" y="0" width="100" height="50" as="geometry"/></mxCell></object>
        <mxCell id="E" value="start link" edge="1" parent="1" source="A" target="B"><mxGeometry relative="1" as="geometry"/></mxCell>
        <mxCell id="H" value="Hidden start" vertex="1" parent="1" visible="0"><mxGeometry x="600" y="0" width="100" height="50" as="geometry"/></mxCell>
        </root></mxGraphModel></diagram></mxfile>
        """
        let container = try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let store = DiagramStore(context: ModelContext(container))
        let session = try DiagramSession(diagram: try store.create(title: "T", file: try DrawioReader.read(Data(xml.utf8)).file), store: store, debounce: .seconds(60))
        return (CanvasController(session: session, palette: .light), session)
    }

    @Test func findsLabelsIgnoringCaseAndMarkup() throws {
        let (_, s) = try make()
        let model = s.currentPage.model
        #expect(model.find("start") == ["A", "C", "E"])        // not the hidden cell
        #expect(model.find("NEXT STEP") == ["B"])               // markup removed
        #expect(model.find("b>") == [])                         // tags are not text
        #expect(model.find("") == [])
        #expect(model.find("   ") == [])
    }

    @Test func findsCustomPropertyValues() throws {
        let (_, s) = try make()
        #expect(s.currentPage.model.find("ana") == ["C"])
    }

    @Test func typingAQuerySelectsTheFirstMatchAndCountsThem() throws {
        let (c, s) = try make()
        c.setFind("start")
        #expect(c.findMatches == ["A", "C", "E"])
        #expect(c.findIndex == 0 && s.selection == ["A"])
    }

    @Test func nextAndPreviousWrapAround() throws {
        let (c, s) = try make()
        c.setFind("start")
        c.findNext(); #expect(s.selection == ["C"])
        c.findNext(); c.findNext(); #expect(s.selection == ["A"])
        c.findPrevious(); #expect(s.selection == ["E"])
    }

    @Test func noMatchLeavesTheSelectionAlone() throws {
        let (c, s) = try make()
        s.selection = ["B"]
        c.setFind("zzz")
        #expect(c.findMatches.isEmpty && c.findIndex == nil && s.selection == ["B"])
        c.findNext()
        #expect(s.selection == ["B"])
    }

    @Test func aMatchIsRevealed() throws {
        let (c, _) = try make()
        var revealed: [CGRect] = []
        c.onReveal = { revealed.append($0) }
        c.setFind("third")
        #expect(revealed == [CGRect(x: 400, y: 0, width: 100, height: 50)])
    }

    @Test func closingFindForgetsTheQuery() throws {
        let (c, _) = try make()
        c.setFind("start")
        c.closeFind()
        #expect(c.findQuery.isEmpty && c.findMatches.isEmpty && !c.showsFind)
    }

    private let start = CanvasTransform(scale: 1, offset: CGPoint(x: 10, y: 10))

    @Test func revealCentersAnOffscreenRectAndKeepsTheZoom() {
        let model = CanvasViewModel()
        model.viewSize = CGSize(width: 800, height: 600)
        model.setContent(CGRect(x: 0, y: 0, width: 100, height: 100), savedView: start)
        model.reveal(CGRect(x: 2000, y: 1000, width: 100, height: 50))
        #expect(model.transform.scale == 1)
        let center = model.transform.toView(CGPoint(x: 2050, y: 1025))
        #expect(abs(center.x - 400) < 0.5 && abs(center.y - 300) < 0.5)
    }

    @Test func revealLeavesAVisibleRectWhereItIs() {
        let model = CanvasViewModel()
        model.viewSize = CGSize(width: 800, height: 600)
        model.setContent(CGRect(x: 0, y: 0, width: 100, height: 100), savedView: start)
        model.reveal(CGRect(x: 100, y: 100, width: 50, height: 50))
        #expect(model.transform == start)
    }
}
