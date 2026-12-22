import XCTest

/// Proves the Garage tab actually renders its three sections on a real device.
///
/// The launch test only proves the app does not crash on start; this taps into the
/// new tab and asserts each section's own heading is on screen, which is the first
/// thing that breaks when a view is wired into the tab bar but never loads.
@MainActor
final class GarageUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testGarageTabRendersEverySection() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-demo"]
        app.launch()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 25), "app never reached foreground")

        let garageTab = app.buttons["Garage"]
        XCTAssertTrue(garageTab.waitForExistence(timeout: 15), "Garage tab is not in the tab bar")
        garageTab.tap()

        // Each heading is the section's own text, so a missing one names the section
        // that failed rather than just "the tab is empty".
        // The card heading is rendered with .textCase(.uppercase), so match
        // case-insensitively instead of guessing the transformed string.
        let messages = app.staticTexts.containing(
            NSPredicate(format: "label ==[c] %@", "Vehicle messages")).firstMatch
        XCTAssertTrue(messages.waitForExistence(timeout: 10),
                      "Vehicle messages card did not render")

        XCTAssertTrue(app.staticTexts["Auto trips"].waitForExistence(timeout: 10),
                      "Auto trips section did not render")
        XCTAssertTrue(app.staticTexts["Documents"].waitForExistence(timeout: 10),
                      "Documents section did not render")
        XCTAssertTrue(app.staticTexts["Costs"].waitForExistence(timeout: 10),
                      "Costs section did not render")

        // The costs section is SwiftData-backed; an empty list must still show its
        // totals, because a blank metric row is the symptom of a container that
        // failed to load.
        XCTAssertTrue(app.staticTexts["THIS YEAR"].exists || app.staticTexts["This year"].exists,
                      "Cost totals missing — the SwiftData container likely failed")
    }

    func testAutoTripToggleIsReachable() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-demo"]
        app.launch()

        let garageTab = app.buttons["Garage"]
        XCTAssertTrue(garageTab.waitForExistence(timeout: 20), "Garage tab is not in the tab bar")
        garageTab.tap()

        let toggle = app.switches.firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "auto-trip switch not found")

        // Turning it on is what asks for Motion access; the app must stay alive
        // whether the prompt is answered or not.
        toggle.tap()
        sleep(2)
        XCTAssertEqual(app.state, .runningForeground,
                       "app left the foreground after enabling auto trip detection")
    }
}
