import XCTest

/// Covers the audit checklist items that an automated test can honestly prove.
///
/// Deliberately excluded, because a passing test would be a lie:
/// - Sign-in persistence needs real Uconnect credentials.
/// - The 45-minute session renewal needs an hour of wall-clock time.
/// - Reverse geocoding and live vehicle data need a real account and network.
///
/// Note on `-uitest-demo`: DemoMode.isActive returns true unconditionally when
/// that launch argument is present, so a UI test can never leave demo mode. The
/// sign-out test therefore asserts the app stays alive and reaches a settled
/// screen, not specifically the login form.
@MainActor
final class ChecklistUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launchDemo() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-demo"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 25), "app never reached foreground")
        return app
    }

    /// Every tab must render its own content. A tab that is wired into the bar
    /// but shows nothing is the exact failure this catches.
    ///
    /// Uses element counts rather than enumerating labels: building an array of
    /// every label races with SwiftUI re-rendering and produces "no matches
    /// found for Element at index N".
    func testEveryTabRendersContent() throws {
        let app = launchDemo()

        for tab in ["Vehicle", "Energy", "Stats", "History", "Garage", "Profile"] {
            let button = app.buttons[tab]
            XCTAssertTrue(button.waitForExistence(timeout: 10), "\(tab) tab missing from the bar")
            button.tap()

            let deadline = Date().addingTimeInterval(10)
            var settled = false
            while Date() < deadline {
                if app.staticTexts.count >= 3 { settled = true; break }
                usleep(250_000)
            }
            XCTAssertTrue(settled, "\(tab) tab rendered fewer than 3 text elements — looks empty")
        }
    }

    /// Sign-out must hand control back without killing the process. The old
    /// implementation called exit(0), which XCTest sees as the app vanishing.
    /// It must also not park on the restoring spinner.
    func testSignOutSettlesWithoutCrashing() throws {
        let app = launchDemo()

        app.buttons["Profile"].tap()
        XCTAssertTrue(app.buttons["Profile"].waitForExistence(timeout: 10), "Profile tab not reached")

        let signOut = app.buttons
            .containing(NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@",
                                    "Exit preview", "Sign out"))
            .firstMatch
        XCTAssertTrue(signOut.waitForExistence(timeout: 15), "no sign-out control on Profile")
        signOut.tap()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20),
                      "app is no longer running — sign-out killed the process")

        // Whatever it lands on, it must not stay on the progress spinner. A
        // settled screen either shows the login form or the app shell.
        let login = app.staticTexts
            .containing(NSPredicate(format: "label CONTAINS[c] %@", "Connect your vehicle"))
            .firstMatch
        let shell = app.buttons["Vehicle"]

        let deadline = Date().addingTimeInterval(20)
        var settled = false
        while Date() < deadline {
            if login.exists || shell.exists { settled = true; break }
            usleep(400_000)
        }
        XCTAssertTrue(settled,
                      "sign-out left the app on neither the login screen nor the shell (spinner hang)")
    }

    /// Trip detection has to survive being flipped repeatedly — it used to leak
    /// a timer per toggle.
    func testAutoTripToggleSurvivesRepeatedToggling() throws {
        let app = launchDemo()

        app.buttons["Garage"].tap()
        XCTAssertTrue(app.staticTexts["Auto trips"].waitForExistence(timeout: 10),
                      "Auto trips section did not render")

        let toggle = app.switches.firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "trip toggle not found")

        for _ in 0..<3 {
            toggle.tap()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10),
                          "app died while toggling trip detection")
        }
    }

    /// Trip rows carry a percentage label for the EV portion. Demo data may have
    /// no trips at all, so this only fails when a row exists but shows no bar.
    func testHistoryTripRowsShowPercentages() throws {
        let app = launchDemo()

        app.buttons["History"].tap()
        XCTAssertTrue(app.buttons["History"].waitForExistence(timeout: 10), "History tab not reached")

        let hasPercent = app.staticTexts
            .containing(NSPredicate(format: "label CONTAINS %@", "%"))
            .firstMatch
            .waitForExistence(timeout: 5)
        let hasTripRows = app.staticTexts
            .containing(NSPredicate(format: "label CONTAINS[c] %@", " mi"))
            .firstMatch
            .exists

        if hasTripRows {
            XCTAssertTrue(hasPercent, "trip rows rendered without any percentage label")
        }
    }
}
