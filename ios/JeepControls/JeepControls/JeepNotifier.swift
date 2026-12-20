import Foundation
import UserNotifications

/// Without a delegate, iOS swallows notification banners while the app is in the
/// foreground. Returning `.banner` here makes the system banner appear even when
/// the user is looking at the app, alongside our in-app banner.
///
/// Deliberately *not* main-actor isolated: `UNUserNotificationCenterDelegate`'s
/// async requirement receives non-Sendable parameters, which the main actor
/// rejects under strict concurrency.
final class JeepNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

/// Local notifications for remote-command outcomes.
///
/// These fire from the device itself the moment the backend reports a result,
/// so they work while the app is open or briefly backgrounded. Delivering them
/// when the app is fully closed would need APNs + a push server.
@MainActor
enum JeepNotifier {
    private static var askedThisLaunch = false

    /// Strong reference: UNUserNotificationCenter holds its delegate weakly.
    static let delegate = JeepNotificationDelegate()

    /// Install the foreground-presentation delegate. Call once at launch.
    static func configure() {
        UNUserNotificationCenter.current().delegate = delegate
    }

    /// Ask once per launch. Safe to call repeatedly.
    static func requestAuthorizationIfNeeded() async {
        // Screenshot/UI-test runs must never show the system permission alert —
        // it would cover the very screens we are photographing.
        guard !ProcessInfo.processInfo.arguments.contains("-uitest-demo") else { return }
        guard !askedThisLaunch else { return }
        askedThisLaunch = true
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    /// Post an immediate notification about a command outcome.
    static func commandResult(action: JeepAction, result: CommandResponse) {
        let content = UNMutableNotificationContent()
        content.sound = .default

        if result.isUnsupported {
            content.title = "\(action.title) not available"
            content.body = result.detail ?? "This vehicle cannot perform that command."
        } else if result.state == "failed" {
            content.title = "\(action.title) failed"
            content.body = result.detail ?? "The vehicle rejected the command."
        } else if result.isConfirmed {
            content.title = "\(action.title) confirmed"
            content.body = "The vehicle reported success."
        } else {
            // Sent but unconfirmed: say so plainly rather than implying success.
            content.title = "\(action.title) sent"
            content.body = "The vehicle has not confirmed yet."
        }

        let request = UNNotificationRequest(
            identifier: "jeep.\(action.rawValue).\(UUID().uuidString)",
            content: content,
            trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
