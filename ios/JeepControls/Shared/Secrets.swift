import Foundation

/// Jeep account credentials.
///
/// ⚠️ DO NOT commit real values here. This file is a template.
///
/// The running app no longer uses these — `BackendConfig` in `JeepAPI.swift`
/// talks to the FastAPI backend over Tailscale, and the Stellantis login
/// happens server-side (`~/projects/jeep-widget/.env` on the backend host).
/// These fields exist only for a future on-device auth flow; move them to
/// Keychain before wiring that up.
enum Secrets {
    static let email = ProcessInfo.processInfo.environment["JEEP_EMAIL"] ?? ""
    static let password = ProcessInfo.processInfo.environment["JEEP_PASSWORD"] ?? ""
    static let pin = ProcessInfo.processInfo.environment["JEEP_PIN"] ?? ""
    static let vin = ProcessInfo.processInfo.environment["JEEP_VIN"] ?? ""
}
