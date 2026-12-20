import XCTest

/// App Store screenshots in demo mode — no account, no vehicle, no network.
@MainActor
final class ScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCaptureScreens() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-demo"]
        setupSnapshot(app)
        app.launch()

        // Give the demo dashboard a moment to render.
        _ = app.wait(for: .runningForeground, timeout: 20)
        sleep(3)
        snapshot("01-Vehicle")

        for (label, name) in [("Energy", "02-Energy"), ("Stats", "03-Stats"),
                              ("History", "04-History"), ("Profile", "05-Profile")] {
            let tab = app.buttons[label]
            if tab.waitForExistence(timeout: 5) {
                tab.tap()
                sleep(2)
                snapshot(name)
            } else {
                print("tab not found: \(label)")
            }
        }
    }
}
