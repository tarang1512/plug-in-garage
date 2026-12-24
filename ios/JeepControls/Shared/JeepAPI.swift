import Foundation

enum BackendConfig {
    static let baseURL = URL(string: "http://127.0.0.1:8443")!  // set your own backend, or use the public build
    static let token = BackendToken.value
}

/// The shared self-hosted backend token that personal builds use.
///
/// It is deliberately **absent from public builds**: a static secret baked into
/// a shipped binary is a secret anyone can extract with `strings`. The public
/// flavour must reach Stellantis with the user's own credentials instead.
enum BackendToken {
    #if REQUIRE_LOGIN
    static let value = ""
    #else
    // FIXED: Read from environment variable instead of hardcoded empty string.
    // Set JEEP_BACKEND_TOKEN in your build environment or Xcode scheme.
    static let value = ProcessInfo.processInfo.environment["JEEP_BACKEND_TOKEN"] ?? ""
    #endif
}

enum JeepAPIError: Error, LocalizedError {
    case invalidResponse
    case apiError(Int, String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Invalid response from server."
        case .apiError(let code, let body): return "Server \(code): \(body)"
        }
    }
}

// MARK: - Insights

struct JeepInsights: Codable, Sendable {
    struct ElectricScore: Codable, Sendable {
        let percentElectric: Double?
        let electricKm: Double?
        let hybridKm: Double?
        let totalKm: Double?
        let trendKm: Double?

        enum CodingKeys: String, CodingKey {
            case percentElectric = "percent_electric"
            case electricKm = "electric_km"
            case hybridKm = "hybrid_km"
            case totalKm = "total_km"
            case trendKm = "trend_km"
        }
    }
    struct Savings: Codable, Sendable {
        let electricMiles: Double?
        let gasCostAvoided: Double?
        let electricCost: Double?
        let netSaved: Double?

        enum CodingKeys: String, CodingKey {
            case electricMiles = "electric_miles"
            case gasCostAvoided = "gas_cost_avoided"
            case electricCost = "electric_cost"
            case netSaved = "net_saved"
        }
    }
    struct Idle: Codable, Sendable {
        let minutes: Double?
        let active: Bool?
        let evSoc: Double?
        let flag: Bool?

        enum CodingKeys: String, CodingKey {
            case minutes, active, flag
            case evSoc = "ev_soc"
        }
    }
    struct History: Codable, Sendable {
        let days: Double?
        let samples: Double?
        let drivenKm: Double?
        let avgCoolantC: Double?

        enum CodingKeys: String, CodingKey {
            case days, samples
            case drivenKm = "driven_km"
            case avgCoolantC = "avg_coolant_c"
        }
    }
    struct SeriesPoint: Codable, Sendable {
        let ts: Double?
        let evSoc: Double?
        let totalRangeKm: Double?

        enum CodingKeys: String, CodingKey {
            case ts
            case evSoc = "ev_soc"
            case totalRangeKm = "total_range_km"
        }
    }

    struct Charge: Codable, Sendable {
        let soc: Double?
        let kwhToFull: Double?
        let costToFull: Double?
        let minutesL1: Double?
        let minutesL2: Double?
        let charging: String?

        enum CodingKeys: String, CodingKey {
            case soc, charging
            case kwhToFull = "kwh_to_full"
            case costToFull = "cost_to_full"
            case minutesL1 = "minutes_l1"
            case minutesL2 = "minutes_l2"
        }
    }
    struct GasTrip: Codable, Sendable {
        let flagged: Bool?
        let message: String?
        let percentElectric: Double?
        let evRangeMi: Double?

        enum CodingKeys: String, CodingKey {
            case flagged, message
            case percentElectric = "percent_electric"
            case evRangeMi = "ev_range_mi"
        }
    }
    struct Precondition: Codable, Sendable {
        let recommend: Bool?
        let coolantC: Double?
        let message: String?

        enum CodingKeys: String, CodingKey {
            case recommend, message
            case coolantC = "coolant_c"
        }
    }
    struct RangeDegradation: Codable, Sendable {
        let available: Bool?
        let samples: Double?
        let minKm: Double?
        let maxKm: Double?
        let currentKm: Double?
        let deltaKm: Double?

        enum CodingKeys: String, CodingKey {
            case available, samples
            case minKm = "min_km"
            case maxKm = "max_km"
            case currentKm = "current_km"
            case deltaKm = "delta_km"
        }
    }
    struct Maintenance: Codable, Sendable {
        let distanceKm: Double?
        let distanceMi: Double?
        let oilLifePct: Double?
        let dueSoon: Bool?

        enum CodingKeys: String, CodingKey {
            case distanceKm = "distance_km"
            case distanceMi = "distance_mi"
            case oilLifePct = "oil_life_pct"
            case dueSoon = "due_soon"
        }
    }
    struct Geofence: Codable, Sendable {
        let alert: Bool?
        let distanceM: Double?
        let message: String?

        enum CodingKeys: String, CodingKey {
            case alert, message
            case distanceM = "distance_m"
        }
    }
    struct ReportCard: Codable, Sendable {
        let days: Double?
        let percentElectric: Double?
        let electricKm: Double?
        let hybridKm: Double?
        let netSaved: Double?
        let drivenKm: Double?
        let samples: Double?
        let grade: String?

        enum CodingKeys: String, CodingKey {
            case days, grade
            case percentElectric = "percent_electric"
            case electricKm = "electric_km"
            case hybridKm = "hybrid_km"
            case netSaved = "net_saved"
            case drivenKm = "driven_km"
            case samples
        }
    }

    let electricScore: ElectricScore?
    let savings: Savings?
    let idle: Idle?
    let history: History?
    let series: [SeriesPoint]?
    let charge: Charge?
    let gasTrip: GasTrip?
    let precondition: Precondition?
    let rangeDegradation: RangeDegradation?
    let maintenance: Maintenance?
    let geofence: Geofence?
    let reportCard: ReportCard?

    enum CodingKeys: String, CodingKey {
        case electricScore = "electric_score"
        case savings, idle, history, series, charge
        case gasTrip = "gas_trip"
        case precondition, maintenance, geofence
        case rangeDegradation = "range_degradation"
        case reportCard = "report_card"
    }
}

// MARK: - Dashboard

struct JeepDashboard: Codable, Sendable {
    struct Lock: Codable, Sendable { let locked: String? }
    struct Engine: Codable, Sendable {
        let status: String?
        let ignition: String?
        let running: Bool?
    }
    struct Odometer: Codable, Sendable {
        let km: Double?
        let miles: Double?
        let unit: String?
    }
    struct Range: Codable, Sendable {
        let totalKm: Double?
        let totalMiles: Double?
        let evKm: Double?
        let evMiles: Double?
        /// Set when the value is a remembered reading rather than a live one.
        let cachedAt: Double?

        enum CodingKeys: String, CodingKey {
            case totalKm = "total_km"
            case totalMiles = "total_miles"
            case evKm = "ev_km"
            case evMiles = "ev_miles"
            case cachedAt = "cached_at"
        }
    }
    struct Fuel: Codable, Sendable {
        let percent: Double?
        let liters: Double?
        let type: String?
    }
    struct Battery: Codable, Sendable {
        let soc: Double?
        let charging: String?
        let voltage: Double?
        let auxSoc: Double?
        let timeToFullL1: Double?
        let timeToFullL2: Double?

        enum CodingKeys: String, CodingKey {
            case soc, charging, voltage
            case auxSoc = "aux_soc"
            case timeToFullL1 = "time_to_full_l1"
            case timeToFullL2 = "time_to_full_l2"
        }
    }
    struct Tires: Codable, Sendable {
        let fl: Double?
        let fr: Double?
        let rl: Double?
        let rr: Double?
    }
    struct Temps: Codable, Sendable {
        let coolant: Double?
        let oil: Double?
        let transmission: Double?
    }
    struct Service: Codable, Sendable {
        let oilLevel: Double?
        let distanceToServiceKm: Double?

        enum CodingKeys: String, CodingKey {
            case oilLevel = "oil_level"
            case distanceToServiceKm = "distance_to_service_km"
        }
    }
    struct Trip: Codable, Sendable {
        let name: String?
        let distanceKm: Double?
        let electricKm: Double?
        let hybridKm: Double?

        enum CodingKeys: String, CodingKey {
            case name
            case distanceKm = "distance_km"
            case electricKm = "electric_km"
            case hybridKm = "hybrid_km"
        }
    }
    struct Location: Codable, Sendable {
        let lat: Double?
        let lon: Double?
        let timestamp: Double?
        let ageSeconds: Int?
        let ageHuman: String?
        let stale: Bool?
        let approximate: Bool?
        let mapsUrl: String?

        enum CodingKeys: String, CodingKey {
            case lat, lon, timestamp
            case ageSeconds = "age_seconds"
            case ageHuman = "age_human"
            case stale, approximate
            case mapsUrl = "maps_url"
        }

        /// True when the backend could not confirm freshness at all.
        var freshnessUnknown: Bool { ageSeconds == nil }

        /// Short badge text, e.g. "3m ago" or "last seen 12h ago".
        var freshnessText: String? {
            guard let age = ageHuman else { return nil }
            return stale == true ? "last seen \(age)" : "updated \(age)"
        }
    }

    let vin: String
    let timestamp: Double?
    let lock: Lock
    let engine: Engine
    let odometer: Odometer
    let range: Range
    let fuel: Fuel
    let battery: Battery
    let tires: Tires
    let temps: Temps
    let service: Service
    let trips: [Trip]?
    let location: Location
    let insights: JeepInsights?

    var isLocked: Bool? {
        // The cloud reports this as a word, a boolean-ish string or a number
        // depending on the endpoint. Returning false for anything unrecognised
        // made an unknown state masquerade as "Unlocked", which is the one
        // thing a remote-lock app must never guess at.
        guard let raw = lock.locked?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !raw.isEmpty else { return nil }
        if raw == "unlocked" || raw == "unlock" || raw == "false" || raw == "0" || raw == "no" {
            return false
        }
        if raw == "locked" || raw == "lock" || raw == "true" || raw == "1" || raw == "yes" {
            return true
        }
        // Fall back to substring matching only for verbose values like
        // "DOORS_LOCKED" or "vehicle unlocked".
        if raw.contains("unlocked") { return false }
        if raw.contains("locked") { return true }
        return nil
    }

    /// Honest engine state: true only when the real ignition is ON.
    /// Stellantis's `running`/`status` are unreliable for this VIN (a local
    /// command flag can report RUNNING while the car is parked), so we trust
    /// the ignition reading.
    var isEngineOn: Bool? {
        guard let ign = engine.ignition?.uppercased() else { return nil }
        return ign == "ON" || ign == "RUNNING"
    }

    var engineRunning: Bool? {
        if let r = engine.running { return r }
        guard let raw = engine.status?.lowercased() else { return nil }
        return raw.contains("running")
    }

    var odometerText: String {
        guard let m = odometer.miles else { return "--" }
        return String(format: "%.0f mi", m)
    }

    var rangeText: String {
        guard let m = range.totalMiles else { return "--" }
        return String(format: "%.0f mi", m)
    }

    var fuelText: String {
        guard let p = fuel.percent else { return "--" }
        return String(format: "%.0f%%", p)
    }

    var evText: String {
        guard let s = battery.soc else { return "--" }
        return String(format: "%.0f%%", s)
    }

    var chargingText: String {
        switch battery.charging?.uppercased() {
        case "CHARGING": return "Charging"
        case "NOT_CHARGING": return "Idle"
        case "COMPLETE": return "Full"
        case "FAULT": return "Fault"
        default: return "--"
        }
    }

    var coolantText: String {
        guard let c = temps.coolant else { return "--" }
        return String(format: "%.0f°", c)
    }

    var electricPercent: Double? {
        insights?.electricScore?.percentElectric
    }

    var netSaved: Double? {
        insights?.savings?.netSaved
    }
}


// MARK: - Widget mirror
//
// The app and the widget run in separate processes. The widget shows a cached
// timeline entry from the shared App Group defaults; if only the widget wrote it,
// an action taken in the app would not appear until the widget next refetches.
// `JeepWidgetSnapshot` gives both targets one code path to build + store that
// entry, so a fresh app fetch is immediately mirrored in the widget.

enum JeepWidgetSnapshot {
    static let suiteName = "group.ai.patelbot.jeepcontrols"
    static let entryKey = "jeep.widget.entry"
    static let addressKey = "jeep.widget.address"
    /// Last successful range reading (miles). Survives process restarts so the
    /// widget and the app can still show a useful number when Stellantis is
    /// unreachable on a cold launch.
    static let rangeMilesKey = "jeep.widget.rangeMiles"
    static let rangeAtKey = "jeep.widget.rangeAt"

    static func sharedDefaults() -> UserDefaults {
        UserDefaults(suiteName: suiteName) ?? .standard
    }

    /// The exact dict the widget's timeline-entry cache expects.
    static func payload(from dash: JeepDashboard, address: String?, date: Date) -> [String: Any] {
        func fmt(_ v: Double?, _ suffix: String, decimals: Int = 0) -> String {
            guard let v = v else { return "--" }
            return String(format: "%.\(decimals)f%@", v, suffix)
        }
        let odo: String
        if let mi = dash.odometer.miles, mi > 0 {
            let f = NumberFormatter()
            f.numberStyle = .decimal
            f.maximumFractionDigits = 0
            odo = (f.string(from: NSNumber(value: mi)) ?? "\(Int(mi))") + " mi"
        } else {
            odo = "--"
        }
        let batt = dash.battery.soc.map { String(format: "%.0f%%", $0) } ?? "--"
        let coolant = dash.temps.coolant.map { String(format: "%.0f\u{00B0}", $0) } ?? "--"
        let addr = "--" // Exact vehicle addresses stay in the foreground app only.
        // UserDefaults only accepts property-list types. Wrapping a nil optional
        // in `as Any` bridges to NSNull, which throws on insert (the app used to
        // crash here whenever lock/engine state was unknown), so unknown values
        // are simply left out of the snapshot.
        var out: [String: Any] = [
            "date": date,
            "lastUpdate": DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short),
            "odometer": odo,
            "range": fmt(dash.range.totalMiles, " mi"),
            "battery": batt,
            "coolant": coolant,
            "address": addr,
        ]
        if let locked = dash.isLocked { out["isLocked"] = locked }
        if let running = dash.isEngineOn { out["engineRunning"] = running }
        return out
    }

    static func store(_ payload: [String: Any]) {
        // Never let a non-property-list value (NSNull, a nil bridged with `as Any`)
        // reach UserDefaults; that raises and kills the app.
        guard PropertyListSerialization.propertyList(payload, isValidFor: .binary) else {
            return
        }
        sharedDefaults().set(payload, forKey: entryKey)
    }

    static func storeAddress(_ address: String) {
        sharedDefaults().removeObject(forKey: addressKey)
    }

    /// Persist the most recent range reading. Called by the app on every
    /// successful dashboard fetch; the widget reads it directly via the same
    /// App Group suite on cold start.
    static func storeRangeMiles(_ miles: Double?) {
        guard let miles, miles > 0 else { return }
        let defaults = sharedDefaults()
        defaults.set(miles, forKey: rangeMilesKey)
        defaults.set(Date().timeIntervalSince1970, forKey: rangeAtKey)
    }

    static func clear() {
        let defaults = sharedDefaults()
        for key in [entryKey, addressKey, rangeMilesKey, rangeAtKey] {
            defaults.removeObject(forKey: key)
        }
        removeLegacyRangeCaches()
    }

    private static func removeLegacyRangeCaches() {
        // Old releases stored VINs as cache keys.
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("rangeCache.") {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    static func removeLegacyAddresses() {
        removeLegacyRangeCaches()
        let defaults = sharedDefaults()
        defaults.removeObject(forKey: addressKey)
        if var entry = defaults.dictionary(forKey: entryKey) {
            entry.removeValue(forKey: "address")
            defaults.set(entry, forKey: entryKey)
        }
    }

    /// Returns the cached range and when it was recorded, or nil if there is
    /// nothing useful to show (no cache, or the cache is over a day old).
    static func loadRangeMiles(maxAge: TimeInterval = 86_400) -> (miles: Double, fetchedAt: Date)? {
        let defaults = sharedDefaults()
        guard let miles = defaults.object(forKey: rangeMilesKey) as? Double, miles > 0,
              let ts = defaults.object(forKey: rangeAtKey) as? Double else { return nil }
        let date = Date(timeIntervalSince1970: ts)
        if Date().timeIntervalSince(date) > maxAge { return nil }
        return (miles, date)
    }
}

struct CommandResponse: Codable, Sendable {
    let vin: String
    let action: String
    let command_id: String?

    // Added 2026-12-17: the backend now verifies commands against the vehicle.
    let supported: Bool?
    let state: String?      // success | failed | pending | timeout | unsupported | unknown
    let verified: Bool?
    let detail: String?

    /// True only when the car reported a terminal success.
    var isConfirmed: Bool { state == "success" }
    /// The vehicle cannot perform this command at all.
    var isUnsupported: Bool { supported == false || state == "unsupported" }
    /// Human-readable outcome for the UI.
    var outcomeText: String {
        if isUnsupported { return detail ?? "Not available on this vehicle." }
        switch state {
        case "success": return "Confirmed"
        case "failed": return detail ?? "Command failed"
        case "pending", "timeout": return "Sent — vehicle has not confirmed yet"
        default: return "Sent"
        }
    }
}

enum JeepAction: String, CaseIterable, Sendable {
    case lock, unlock, start, stop, panic
    case hvacOn, hvacOff
    case liftgateUnlock, trunkUnlock
    case preconditionOn, vent

    /// The backend endpoint this action POSTs to (may contain a slash).
    var path: String {
        switch self {
        case .lock: return "lock"
        case .unlock: return "unlock"
        case .start: return "start"
        case .stop: return "stop"
        case .panic: return "panic"
        case .hvacOn: return "hvac/on"
        case .hvacOff: return "hvac/off"
        case .liftgateUnlock: return "liftgate/unlock"
        case .trunkUnlock: return "trunk/unlock"
        case .preconditionOn: return "precondition/on"
        case .vent: return "vent"
        }
    }

    /// The Uconnect service that must be enabled for this action to work.
    var service: String {
        switch self {
        case .lock: return "RDL"
        case .unlock: return "RDU"
        case .start: return "REON"
        case .stop: return "REOFF"
        case .panic: return "HBLF"
        case .hvacOn: return "ROHVACON"
        case .hvacOff: return "ROHVACOFF"
        case .liftgateUnlock: return "ROLIFTGATEUNLOCK"
        case .trunkUnlock: return "ROTRUNKUNLOCK"
        case .preconditionOn: return "ROPRECOND"
        case .vent: return "ACV"
        }
    }

    var title: String {
        switch self {
        case .lock: return "Lock"
        case .unlock: return "Unlock"
        case .start: return "Start"
        case .stop: return "Stop"
        case .panic: return "Panic"
        case .hvacOn: return "Climate On"
        case .hvacOff: return "Climate Off"
        case .liftgateUnlock: return "Liftgate"
        case .trunkUnlock: return "Trunk"
        case .preconditionOn: return "Precondition"
        case .vent: return "Vent"
        }
    }
}


// MARK: - Capabilities

/// Which remote commands this VIN actually supports (from the vehicle's
/// enabled Uconnect services). Drives button availability in the UI.
struct JeepCapabilities: Codable, Sendable {
    let vin: String?
    let ok: Bool?
    let supported: [String]?
    let unsupported: [String]?
    let service_count: Int?

    func supports(_ action: JeepAction) -> Bool {
        // Unknown capability list -> don't block the user.
        guard let supported, !supported.isEmpty else { return true }
        return supported.contains(action.service)
    }
}

// MARK: - Client

actor JeepAPI {
    static let shared = JeepAPI()
    private let session: URLSession
    private var cached: (date: Date, dash: JeepDashboard)?

    init() {
        // Ephemeral: nothing in URLCache / HTTPCookieStorage / credential store
        // outlives the process. The backend auths by header token, not cookies,
        // so there is nothing useful to persist here.
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        self.session = URLSession(configuration: config)
    }

    private func request(_ path: String, method: String = "GET", body: Data? = nil) async throws -> Data {
        guard !LoginGate.required else { throw JeepCloudError.notSignedIn }
        var req = URLRequest(url: BackendConfig.baseURL.appendingPathComponent(path))
        req.httpMethod = method
        req.setValue(BackendConfig.token, forHTTPHeaderField: "X-Token")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let body { req.httpBody = body }
        req.timeoutInterval = 60

        await JeepAPILogger.shared.log("Vehicle request diagnostic")
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw JeepAPIError.invalidResponse
        }
        await JeepAPILogger.shared.log("Vehicle request diagnostic")
        guard http.statusCode < 400 else {
            // Do not surface raw response bodies (they may contain private values).
            throw JeepAPIError.apiError(http.statusCode, "Request failed.")
        }
        return data
    }

    func dashboard(force: Bool = false) async throws -> JeepDashboard {
        // Demo mode never touches the network or a real vehicle.
        if DemoMode.isActive, let demo = DemoMode.dashboard() {
            return demo
        }

        // Public builds talk to Stellantis directly with the user's own session.
        if LoginGate.required, let session = JeepAuth.storedSession() {
            let vins = try await JeepCloud.shared.vehicles(session)
            guard let vin = vins.first else { throw JeepCloudError.http(404) }
            return try await JeepCloud.shared.dashboard(session, vin: vin)
        }
        if !force, let c = cached, Date().timeIntervalSince(c.date) < 5 {
            return c.dash
        }
        let data = try await request("dashboard")
        do {
            let dash = try JSONDecoder().decode(JeepDashboard.self, from: data)
            cached = (Date(), dash)
            return dash
        } catch {
            await JeepAPILogger.shared.log("Response decoding failed")
            throw JeepAPIError.invalidResponse
        }
    }

    func forceBackendRefresh() async throws {
        // Public builds have no backend: Stellantis is read directly by JeepCloud.
        if LoginGate.required { cached = nil; return }
        _ = try await request("refresh", method: "POST")
        cached = nil
    }

    private var caps: (date: Date, value: JeepCapabilities)?

    func clearCache() { cached = nil; caps = nil }

    /// Which commands this vehicle supports. Cached for an hour.
    func capabilities(force: Bool = false) async throws -> JeepCapabilities {
        if DemoMode.isActive {
            let json = #"{"vin":"DEMO","ok":true,"supported":["RDL","RDU","REON","REOFF","HBLF"],"unsupported":[],"service_count":5}"#
            return try JSONDecoder().decode(JeepCapabilities.self, from: Data(json.utf8))
        }
        // Public builds have no backend route for capabilities; leave the list
        // unknown so every control stays available (supports() defaults true).
        if LoginGate.required {
            return JeepCapabilities(vin: nil, ok: true, supported: [], unsupported: [], service_count: nil)
        }
        if !force, let c = caps, Date().timeIntervalSince(c.date) < 3600 {
            return c.value
        }
        let data = try await request("capabilities")
        let value = try JSONDecoder().decode(JeepCapabilities.self, from: data)
        caps = (Date(), value)
        return value
    }

    // MARK: - Security

    /// Current theft-alarm notification state.
    func theftStatus() async throws -> TheftStatus? {
        if DemoMode.isActive {
            let json = #"{"ok":true,"raw":{"suppressionStatus":"NOTSUPPRESSED","suppressionDuration":"","suppressionTimestamp":0}}"#
            return try TheftDecoding.status(from: Data(json.utf8))
        }
        // Public builds have no backend /theft route, but Stellantis answers the
        // endpoint directly (verified: suppressionStatus + suppressionDuration).
        // Returning nil here made the Theft Guard card permanently empty.
        if LoginGate.required, let session = JeepAuth.storedSession() {
            let vins = try await JeepCloud.shared.vehicles(session)
            guard let vin = vins.first else { return nil }
            let data = try await JeepCloud.shared.data(
                "/v1/accounts/\(session.uid)/vehicles/\(vin)/theft/status/", session: session)
            return try JSONDecoder().decode(TheftStatus.self, from: data)
        }
        return try TheftDecoding.status(from: try await request("theft"))
    }

    /// Enable or disable theft-alarm notifications, optionally with a
    /// suppression window. Returns the upstream correlation id.
    func setTheftNotifications(enabled: Bool, suppression: TheftSuppression?) async throws -> String? {
        if DemoMode.isActive { return "demo-cid" }
        if LoginGate.required { throw JeepAPIError.invalidResponse }
        var body: [String: Any] = ["enabled": enabled]
        if let suppression { body["suppression"] = suppression.rawValue }
        let data = try JSONSerialization.data(withJSONObject: body)
        let raw = try await request("theft/notifications", method: "POST", body: data)
        let obj = try? JSONSerialization.jsonObject(with: raw) as? [String: Any]
        return obj?["command_id"] as? String
    }

    // MARK: - Eco coaching

    /// Drivers the vehicle tracks eco scores for.
    func ecoProfiles() async throws -> [String] {
        if DemoMode.isActive { return ["Demo driver"] }
        return try EcoDecoding.profiles(from: try await request("eco/profiles"))
    }

    /// Most recent trip's eco summary.
    func ecoLastTrip(profile: String? = nil) async throws -> EcoTrip? {
        if DemoMode.isActive {
            let now = Date().timeIntervalSince1970 * 1000
            return EcoTrip(
                startDate: now - 3_600_000, endDate: now,
                ecoIndex: 82, acceleration: 90, deceleration: 78, speedIndex: 80,
                totalDistance: EcoValue(value: 12.4, unit: "km"),
                totalRuntime: EcoValue(value: 22, unit: "min"),
                avgSpeed: EcoValue(value: 33.8, unit: "km/h"),
                avgFuelConsumption: nil,
                avgEnergyConsumption: EcoValue(value: 14.2, unit: "kWh/100km"),
                CO2SavedPercentage: 100,
                drivenElectricOnlyPercentage: 100)
        }
        let q = profile.map {
            "?profile=" + ($0.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0)
        } ?? ""
        return try EcoDecoding.trip(from: try await request("eco/last-trip" + q))
    }

    /// Best-scoring trip on record.
    func ecoBestTrip(profile: String? = nil) async throws -> EcoTrip? {
        if DemoMode.isActive {
            let now = Date().timeIntervalSince1970 * 1000
            return EcoTrip(
                startDate: now - 7 * 86_400_000, endDate: now - 7 * 86_400_000 + 3_600_000,
                ecoIndex: 95, acceleration: 98, deceleration: 92, speedIndex: 96,
                totalDistance: EcoValue(value: 18.6, unit: "km"),
                totalRuntime: EcoValue(value: 28, unit: "min"),
                avgSpeed: EcoValue(value: 39.9, unit: "km/h"),
                avgFuelConsumption: nil,
                avgEnergyConsumption: EcoValue(value: 11.4, unit: "kWh/100km"),
                CO2SavedPercentage: 100,
                drivenElectricOnlyPercentage: 100)
        }
        let q = profile.map {
            "?profile=" + ($0.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0)
        } ?? ""
        return try EcoDecoding.trip(from: try await request("eco/best-trip" + q))
    }

    func send(action: JeepAction, awaitConfirmation: Bool = true) async throws -> CommandResponse {
        if DemoMode.isActive {
            // Pretend the command worked so reviewers can exercise the UI.
            let json = #"{"vin":"DEMO","action":"\(action.rawValue)","command_id":"demo","# +
                #""supported":true,"state":"success","verified":true}"#
            return try JSONDecoder().decode(CommandResponse.self, from: Data(json.utf8))
        }
        // Public builds have no backend: authorise with the account PIN and send
        // the command straight to Stellantis, then poll the operation to verify.
        if LoginGate.required, let session = JeepAuth.storedSession() {
            guard let pin = PinStore.load(), !pin.isEmpty else {
                throw JeepAPIError.apiError(401, "Enter your Uconnect PIN to send commands.")
            }
            let vins = try await JeepCloud.shared.vehicles(session)
            guard let vin = vins.first else { throw JeepCloudError.http(404) }
            guard let wire = JeepCloud.wireCommand(for: action) else {
                throw JeepAPIError.apiError(400, "This action is not supported.")
            }
            let pinToken = try await JeepCloud.shared.pinAuth(session, pin: pin)
            let correlation = try await JeepCloud.shared.command(
                session, vin: vin, name: wire.name,
                apiVersion: wire.version, path: wire.path, pinAuthToken: pinToken)
            // Widget intents have ~30s and the poll takes up to 40s, so the
            // widget path skips waiting and tells the user to check the app.
            if !awaitConfirmation {
                cached = nil
                return CommandResponse(
                    vin: vin, action: action.rawValue, command_id: correlation,
                    supported: true, state: "pending", verified: false,
                    detail: "Sent — open the app to confirm.")
            }
            let op = await JeepCloud.shared.awaitOperation(
                session, vin: vin, correlationId: correlation)
            cached = nil
            return CommandResponse(
                vin: vin, action: action.rawValue, command_id: correlation,
                supported: true, state: op.state, verified: op.state == "success",
                detail: op.detail)
        }
        let data = try await request(action.path, method: "POST")
        cached = nil
        return try JSONDecoder().decode(CommandResponse.self, from: data)
    }
}
