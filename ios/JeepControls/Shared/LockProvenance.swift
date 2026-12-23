import Foundation

/// What the app can honestly say about the lock when the vehicle reports nothing.
///
/// The v3 status payload has no door/lock field for this VIN, and the v1
/// `remote/status/` endpoint answers with an empty object, so there is no
/// vehicle-reported lock state to display. But a **confirmed** lock/unlock
/// command is a fact: the cloud accepted it and the car acted on it.
///
/// This records that fact with its timestamp so the UI can say "Locked —
/// from your command 3 min ago" instead of an unexplained padlock. It is
/// deliberately short-lived: a stale command is not evidence about the car now,
/// because someone can use the physical key at any time.
enum LastKnownLock {
    private static let stateKey = "lock.lastCommand.state"
    private static let atKey = "lock.lastCommand.at"

    /// Trustworthy window. Beyond this, the app goes back to "unknown" rather
    /// than implying the car is still in that state.
    static let maxAge: TimeInterval = 30 * 60

    static func record(locked: Bool) {
        let d = UserDefaults.standard
        d.set(locked, forKey: stateKey)
        d.set(Date().timeIntervalSince1970, forKey: atKey)
    }

    /// The recorded state, if recent enough to still mean something.
    static var current: (locked: Bool, at: Date)? {
        let d = UserDefaults.standard
        guard d.object(forKey: stateKey) != nil else { return nil }
        let at = d.double(forKey: atKey)
        guard at > 0 else { return nil }
        let date = Date(timeIntervalSince1970: at)
        guard date.timeIntervalSinceNow > -maxAge else { return nil }
        return (d.bool(forKey: stateKey), date)
    }

    static func clear() {
        let d = UserDefaults.standard
        d.removeObject(forKey: stateKey)
        d.removeObject(forKey: atKey)
    }

    /// "3 min ago" / "just now", for the provenance line.
    static func ageText(_ date: Date) -> String {
        let age = Date().timeIntervalSince(date)
        if age < 60 { return "just now" }
        if age < 3600 { return "\(Int(age / 60)) min ago" }
        return "\(Int(age / 3600)) h ago"
    }
}
