import XCTest

/// Records a reviewer-facing walkthrough: launch, sample data, every tab,
/// then the delete-data flow. Pauses are deliberate so a screen recording
/// captures each screen long enough to read.
@MainActor
final class DemoWalkthrough: XCTestCase {
    func testWalkthrough() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-demo"]
        app.launch()
        sleep(3)

        // Login screen → preview
        let preview = app.buttons["Preview with sample data"]
        if preview.waitForExistence(timeout: 8) {
            preview.tap()
        }
        sleep(4)

        for label in ["Energy", "Stats", "History", "Profile"] {
            let tab = app.buttons[label]
            if tab.waitForExistence(timeout: 5) {
                tab.tap()
                sleep(4)
            }
        }

        // Account deletion path
        let signOut = app.buttons["Sign out and delete data"]
        if signOut.waitForExistence(timeout: 5) {
            signOut.tap()
            sleep(3)
            let confirm = app.buttons["Delete and sign out"]
            if confirm.waitForExistence(timeout: 5) { confirm.tap() }
            sleep(2)
        }
    }
}
