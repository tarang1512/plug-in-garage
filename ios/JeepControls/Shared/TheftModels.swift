import Foundation

// MARK: - Security / theft-alarm models (/theft, /theft/notifications)

struct TheftStatus: Codable, Sendable {
    let suppressionStatus: String?
    let suppressionDuration: String?
    let suppressionTimestamp: Double?

    /// True when notifications are currently being held back.
    var isSuppressed: Bool {
        (suppressionStatus ?? "").uppercased() == "SUPPRESSED"
    }
}

private struct TheftEnvelope: Codable, Sendable {
    let ok: Bool?
    let raw: TheftStatus?
    let error: String?
}

enum TheftDecoding {
    static func status(from data: Data) throws -> TheftStatus? {
        let env = try JSONDecoder().decode(TheftEnvelope.self, from: data)
        if env.ok == false { throw JeepAPIError.apiError(400, env.error ?? "theft status unavailable") }
        return env.raw
    }
}

/// Suppression windows the vehicle accepts.
enum TheftSuppression: String, CaseIterable, Identifiable {
    case twoHours = "TWOHOURS"
    case fourHours = "FOURHRS"
    case twelveHours = "TWELVEHRS"
    case oneDay = "TWENTYFOURHRS"
    case threeDays = "THREEDAYS"
    case sevenDays = "SEVENDAYS"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .twoHours: return "2 hours"
        case .fourHours: return "4 hours"
        case .twelveHours: return "12 hours"
        case .oneDay: return "1 day"
        case .threeDays: return "3 days"
        case .sevenDays: return "7 days"
        }
    }
}
