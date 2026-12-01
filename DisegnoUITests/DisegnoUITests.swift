import XCTest

final class DisegnoUITests: XCTestCase {
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-inMemoryStore"]   // never touch the real library
        app.launch()
        app.activate()
        return app
    }

    @MainActor
    func testAppLaunches() {
        let app = launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor
    func testCreateADiagramFromTheGalleryAndReopenIt() {
        let app = launch()

        // The empty gallery offers a first diagram.
        let create = app.buttons["New Diagram"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.click()

        // The sheet offers a blank canvas and templates.
        let blank = app.buttons["template-blank"].firstMatch
        XCTAssertTrue(blank.waitForExistence(timeout: 5))
        blank.click()

        // The editor opens; go back to the gallery.
        let back = app.buttons["Gallery"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.click()

        // The new diagram is on a card; opening it shows the editor again.
        let card = app.descendants(matching: .any).matching(identifier: "diagramCard").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.doubleClick()
        XCTAssertTrue(app.buttons["Gallery"].firstMatch.waitForExistence(timeout: 5))
    }

    /// Whether Edit > Undo is enabled (SwiftUI's built-in menu does not show the action name).
    @MainActor
    private func undoIsEnabled(_ app: XCUIApplication) -> Bool {
        let edit = app.menuBars.menuBarItems["Edit"]
        edit.click()
        let undo = edit.menus.menuItems["Undo"]
        _ = undo.waitForExistence(timeout: 3)
        let enabled = undo.isEnabled
        app.typeKey(.escape, modifierFlags: [])
        return enabled
    }

    @MainActor
    private func chooseUndo(_ app: XCUIApplication) {
        let edit = app.menuBars.menuBarItems["Edit"]
        edit.click()
        edit.menus.menuItems["Undo"].click()
    }

    @MainActor
    func testAddShapesFromTheSidebarAndConnectThem() {
        let app = launch()
        let create = app.buttons["New Diagram"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.click()
        let blank = app.buttons["template-blank"].firstMatch
        XCTAssertTrue(blank.waitForExistence(timeout: 5))
        blank.click()

        // Nothing to undo in a new diagram; clicking a sidebar item adds a shape in the middle of the view.
        let rectangle = app.buttons["Rectangle"].firstMatch
        XCTAssertTrue(rectangle.waitForExistence(timeout: 5))
        XCTAssertFalse(undoIsEnabled(app))
        rectangle.click()
        XCTAssertTrue(undoIsEnabled(app))

        // The new shape is centered in the canvas (right of the 260 pt sidebar). Hover it, then click its east arrow.
        let window = app.windows.firstMatch
        let frame = window.frame
        let canvasCenter = CGVector(dx: 261 + (frame.width - 261) / 2, dy: frame.height / 2)
        let origin = window.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(canvasCenter).hover()
        let arrow = origin.withOffset(CGVector(dx: canvasCenter.dx + 60 + 28, dy: canvasCenter.dy))
        arrow.hover()
        arrow.click()

        // The click added a connected copy: one undo takes it away and the shape's own add is still there to undo.
        chooseUndo(app)
        XCTAssertTrue(undoIsEnabled(app))
    }

    @MainActor
    func testTheFormatPanelEditsTheSelectionAndLayers() {
        let app = launch()
        let create = app.buttons["New Diagram"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.click()
        let blank = app.buttons["template-blank"].firstMatch
        XCTAssertTrue(blank.waitForExistence(timeout: 5))
        blank.click()
        let rectangle = app.buttons["Rectangle"].firstMatch
        XCTAssertTrue(rectangle.waitForExistence(timeout: 5))
        rectangle.click()

        // With a shape selected the panel offers Style, Text and Arrange.
        let format = app.buttons["Format"].firstMatch
        XCTAssertTrue(format.waitForExistence(timeout: 5))
        format.click()
        XCTAssertTrue(app.radioButtons["Style"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.radioButtons["Arrange"].firstMatch.exists)

        // Layers: add one; it is an undoable edit.
        app.radioButtons["Layers"].firstMatch.click()
        let add = app.buttons["Add Layer"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.click()
        XCTAssertTrue(app.staticTexts["Layer 2"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheExportSheetOpensAndCancels() {
        let app = launch()
        let create = app.buttons["New Diagram"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.click()
        let blank = app.buttons["template-blank"].firstMatch
        XCTAssertTrue(blank.waitForExistence(timeout: 5))
        blank.click()
        let rectangle = app.buttons["Rectangle"].firstMatch
        XCTAssertTrue(rectangle.waitForExistence(timeout: 5))
        rectangle.click()

        app.typeKey("e", modifierFlags: .command)
        let sheetTitle = app.staticTexts["Export"].firstMatch
        XCTAssertTrue(sheetTitle.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Export…"].firstMatch.exists)
        app.buttons["Cancel"].firstMatch.click()
        XCTAssertTrue(app.buttons["Gallery"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testFindOpensTypesAndCloses() {
        let app = launch()
        let create = app.buttons["New Diagram"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.click()
        let blank = app.buttons["template-blank"].firstMatch
        XCTAssertTrue(blank.waitForExistence(timeout: 5))
        blank.click()
        let rectangle = app.buttons["Rectangle"].firstMatch
        XCTAssertTrue(rectangle.waitForExistence(timeout: 5))
        rectangle.click()

        app.typeKey("f", modifierFlags: .command)
        let field = app.textFields["findField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("nothing like this")
        XCTAssertTrue(app.staticTexts["No matches"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Close Find"].firstMatch.click()
        XCTAssertFalse(field.waitForExistence(timeout: 1))
    }

    @MainActor
    func testTheMinimapTogglesFromTheMenu() {
        let app = launch()
        let create = app.buttons["New Diagram"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.click()
        let blank = app.buttons["template-blank"].firstMatch
        XCTAssertTrue(blank.waitForExistence(timeout: 5))
        blank.click()
        XCTAssertTrue(app.buttons["Rectangle"].firstMatch.waitForExistence(timeout: 5))

        app.typeKey("o", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.descendants(matching: .any)["Minimap"].firstMatch.waitForExistence(timeout: 5))
        app.typeKey("o", modifierFlags: [.command, .shift])
        XCTAssertFalse(app.descendants(matching: .any)["Minimap"].firstMatch.waitForExistence(timeout: 1))
    }
}
