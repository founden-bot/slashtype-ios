import XCTest

final class ComputerTests: XCTestCase {
    func testComputer() {
        let app = XCUIApplication()
        app.launchArguments = ["-samples", "YES", "-welcomed", "YES", "-sample-library", "YES"]
        app.launch()
        let computer = app.buttons["computer"].firstMatch
        XCTAssertTrue(computer.waitForExistence(timeout: 20))
        computer.tap()
        let copy = app.buttons["copy-selection"].firstMatch
        let first = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "/addr")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        XCTAssertTrue(copy.waitForExistence(timeout: 8))
        XCTAssertTrue(copy.isEnabled)
        XCTAssertTrue(first.isSelected)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "computer-selection"
        shot.lifetime = .keepAlways
        add(shot)
        first.tap()
        XCTAssertTrue(copy.waitForNonExistence(timeout: 5))
    }
}
