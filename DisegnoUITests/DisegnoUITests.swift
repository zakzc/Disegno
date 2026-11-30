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
}
