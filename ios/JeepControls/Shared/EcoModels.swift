import Foundation

// MARK: - Eco coaching models (mirror the /eco/* endpoints)

/// A numeric value with a unit, as Stellantis returns it.
struct EcoValue: Codable, Sendable {
    let value: Double?
    let unit: String?
}

/// One trip's eco-coaching summary.
struct EcoTrip: Codable, Sendable {
    let startDate: Double?
    let endDate: Double?
    let ecoIndex: Double?
    let acceleration: Double?
    let deceleration: Double?
    let speedIndex: Double?
    let totalDistance: EcoValue?
    let totalRuntime: EcoValue?
    let avgSpeed: EcoValue?
    let avgFuelConsumption: EcoValue?
    let avgEnergyConsumption: EcoValue?
    let CO2SavedPercentage: Double?
    let drivenElectricOnlyPercentage: Double?

    var started: Date? { startDate.map { Date(timeIntervalSince1970: $0 / 1000) } }
    var distanceMiles: Double? { totalDistance?.value.map { $0 * 0.621371 } }
    var minutes: Double? { totalRuntime?.value.map { $0 / 60 } }

    /// Sub-scores the vehicle reports, normalised for display.
    var breakdown: [(String, Double)] {
        [("Accel", acceleration ?? 0),
         ("Decel", deceleration ?? 0),
         ("Speed", speedIndex ?? 0)]
    }
}

private struct EcoTripRaw: Codable, Sendable {
    let profile: String?
    let tripSummary: EcoTrip?
}

private struct EcoTripEnvelope: Codable, Sendable {
    let ok: Bool?
    let raw: EcoTripRaw?
    let error: String?
}

private struct EcoProfilesRaw: Codable, Sendable {
    let profiles: [String]?
}

private struct EcoProfilesEnvelope: Codable, Sendable {
    let ok: Bool?
    let raw: EcoProfilesRaw?
    let error: String?
}

// MARK: - Decoding helpers used by JeepAPI

enum EcoDecoding {
    static func trip(from data: Data) throws -> EcoTrip? {
        let env = try JSONDecoder().decode(EcoTripEnvelope.self, from: data)
        if env.ok == false { throw JeepAPIError.apiError(400, env.error ?? "eco unavailable") }
        return env.raw?.tripSummary
    }

    static func profiles(from data: Data) throws -> [String] {
        let env = try JSONDecoder().decode(EcoProfilesEnvelope.self, from: data)
        return env.raw?.profiles ?? []
    }
}
