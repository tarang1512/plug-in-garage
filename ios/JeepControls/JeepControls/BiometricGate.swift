import Foundation
import LocalAuthentication

/// Re-authentication before destructive vehicle commands.
///
/// Locking a car from a phone that someone else picked up is a real risk, so
/// public builds require Face ID / passcode before lock, unlock, start, stop
/// and panic. Personal builds skip it (the owner asked for speed).
enum BiometricGate {
    static var isRequired: Bool { LoginGate.required }

    /// Returns true when the command may proceed.
    static func authorize(reason: String) async -> Bool {
        guard isRequired, !DemoMode.isActive else { return true }

        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        var error: NSError?
        // Prefer biometrics, fall back to the device passcode.
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // Device authentication is mandatory. Fail closed if unavailable.
            return false
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication,
                                                    localizedReason: reason)
        } catch {
            return false
        }
    }
}
