import Foundation

/// Direct client for the Stellantis vehicle API, using the credentials obtained
/// on-device by `JeepAuth`. This is the path that removes the developer's own
/// backend from the public build.
///
/// Wire format mirrors the official app (verified against py-uconnect's traffic):
///   GET /v3/accounts/{uid}/vehicles/{vin}/status/
///   GET /v1/accounts/{uid}/vehicles/{vin}/remote/status/
///   GET /v1/accounts/{uid}/vehicles/{vin}/location/lastknown/
///   GET /v1/accounts/{uid}/vehicles/{vin}/vhr/
/// signed with AWS SigV4, service `execute-api`, region us-east-1.
enum JeepCloudEndpoint {
    static let base = "https://channels.sdpr-02.fcagcv.com"
    static let apiKey = "OgNqp2eAv84oZvMrXPIzP8mR8a6d9bVm1aaH9LqU"
    static let region = "us-east-1"
    static let service = "execute-api"
    static let locale = "en_us"

    /// PIN authentication lives on the MFA gateway, with its own API key, and
    /// takes the vehicle's service-delivery-platform segment in the path.
    static let mfaBase = "https://mfa.fcl-02.fcagcv.com"
    static let mfaKey = "fNQO6NjR1N6W0E5A6sTzR3YY4JGbuPv48Nj9aZci"
    static let sdp = "ignite"
}

// MARK: - Typed payloads (only what the UI needs)

struct CloudUnitValue: Codable, Sendable {
    let value: String?
    let unit: String?

    var number: Double? {
        guard let value else { return nil }
        return Double(value)
    }
}

/// A value the gateway sometimes sends as a string and sometimes as a bool or
/// number. Decoding must not throw for the whole payload just because the shape
/// differs between model years.
struct FlexibleText: Codable, Sendable {
    let raw: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            raw = s
        } else if let b = try? c.decode(Bool.self) {
            raw = b ? "LOCKED" : "UNLOCKED"
        } else if let i = try? c.decode(Int.self) {
            raw = String(i)
        } else {
            raw = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(raw)
    }
}

struct CloudStatus: Codable, Sendable {
    struct UnitValue: Codable, Sendable {
        let value: String?
        let unit: String?
        var number: Double? { value.flatMap(Double.init) }
    }
    struct Fuel: Codable, Sendable {
        struct DistanceToEmpty: Codable, Sendable {
            let value: String?
            let unit: String?
        }
        let distanceToEmpty: DistanceToEmpty?
        let fuelAmountLevel: Double?
        let isFuelLevelLow: Bool?
    }
    struct Odometer: Codable, Sendable {
        struct Inner: Codable, Sendable {
            let value: String?
            let unit: String?
        }
        let odometer: Inner?
    }
    struct Tyre: Codable, Sendable {
        struct Pressure: Codable, Sendable {
            let value: String?
            let unit: String?
        }
        let pressure: Pressure?
        let status: String?
        let type: String?      // FL, FR, RL, RR
        let warning: Bool?
    }
    struct OilLevel: Codable, Sendable {
        let oilLevel: Double?
    }
    struct Trips: Codable, Sendable {
        struct Trip: Codable, Sendable {
            struct Distance: Codable, Sendable {
                let value: String?
                let unit: String?
            }
            let name: String?
            let totalDistance: Distance?
            let totalElectricDistance: Distance?
            let totalHybridDistance: Distance?
        }
        let trips: [Trip]?
    }
    struct VehicleInfo: Codable, Sendable {
        let batteryInfo: Battery?
        let fuel: Fuel?
        let odometer: Odometer?
        let oilLevel: OilLevel?
        let tyrePressure: [Tyre]?
        let enginewatertemp: Double?
        let engineoiltemperature: Double?
        let transmissiontemperature: String?
        let tripsInfo: Trips?
        let totalRangeADA: Double?
        /// Door lock state as the vehicle reports it ("LOCKED"/"UNLOCKED").
        /// The name comes from the FastAPI backend that used to serve this app
        /// (main.py reads `vehicleInfo.doorLockStatus`), not from a guess.
        let doorLockStatus: FlexibleText?
    }
    struct Battery: Codable, Sendable {
        let batteryVoltage: UnitValue?
    }
    struct EVBattery: Codable, Sendable {
        let chargingStatus: String?
        let plugInStatus: Bool?
        let stateOfCharge: Double?
        let totalRange: Double?
        let timeToFullyChargeL1: Double?
        let timeToFullyChargeL2: Double?
    }
    struct EVInfo: Codable, Sendable {
        let battery: EVBattery?
        let ignitionStatus: String?
    }

    let timestamp: Double?
    let vehicleInfo: VehicleInfo?
    let evInfo: EVInfo?
}

struct CloudLocation: Codable, Sendable {
    let latitude: Double?
    let longitude: Double?
    let timeStamp: Double?
    let isLocationApprox: Bool?
}

// MARK: - Errors

enum JeepCloudError: LocalizedError {
    case notSignedIn
    case http(Int)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Sign in to load your vehicle."
        case .http(let code): return "Vehicle service returned \(code)."
        case .decoding(let detail): return "Unexpected data from the vehicle service: \(detail)"
        }
    }
}

// MARK: - Client

actor JeepCloud {
    static let shared = JeepCloud()

    /// Last vehicle-details payload, kept so the Profile tab opens with data
    /// instead of re-requesting on every appear.
    private var cachedDetails: String?

    func clearCache() { cached = nil; cachedDetails = nil; rangeCache.removeAll() }
    private var rangeCache: [String: [String: Double]] = [:]

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 25
        c.httpShouldSetCookies = false
        return URLSession(configuration: c)
    }()

    private func accountHeaders() -> [String: String] {
        [
            "User-Agent": JeepBrand.userAgent,
            "Content-Type": "application/json",
            "x-clientapp-name": "CWP",
            "x-clientapp-version": "1.0",
            "x-originator-type": "web",
            "clientrequestid": String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16)).uppercased(),
            "x-api-key": JeepCloudEndpoint.apiKey,
            "locale": JeepCloudEndpoint.locale,
        ]
    }

    /// Signed GET against the vehicle API.
    ///
    /// The vehicle API answers 403 `INVALID_API_KEY` when the SigV4 signature is
    /// made with credentials it will not accept — typically a Cognito credential
    /// set that has gone stale. Re-mint once from the stored identity token and
    /// retry, so a long-lived session repairs itself instead of showing
    /// "Offline" until the user signs in again.
    func get(_ path: String, credentials s: JeepSession) async throws -> Data {
        do {
            return try await get(path, credentials: s, base: nil)
        } catch JeepCloudError.http(403) {
            await JeepAPILogger.shared.log("cloud 403 — re-minting credentials and retrying once")
            guard let renewed = await JeepAuth.shared.refreshIfPossible(s) else {
                await JeepAPILogger.shared.log("re-mint failed: no usable login token")
                throw JeepCloudError.http(403)
            }
            return try await get(path, credentials: renewed, base: nil)
        }
    }


    private func get(_ path: String, credentials: JeepSession, base: String?) async throws -> Data {
        guard let url = URL(string: (base ?? JeepCloudEndpoint.base) + path) else {
            throw JeepCloudError.http(0)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"

        var headers = accountHeaders()
        let signed = SigV4.headers(
            method: "GET",
            url: url,
            body: nil,
            region: JeepCloudEndpoint.region,
            service: JeepCloudEndpoint.service,
            credentials: credentials.credentials,
            extra: headers)
        for (k, v) in signed { headers[k] = v }

        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }

        await JeepAPILogger.shared.log("Vehicle request (GET)")
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            await JeepAPILogger.shared.log("Vehicle operation failed")
            throw error
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        await JeepAPILogger.shared.log("Vehicle request diagnostic")
        guard code == 200 else {
            await JeepAPILogger.shared.log("Vehicle request diagnostic")
            throw JeepCloudError.http(code)
        }
        return data
    }

    /// VINs on the account (v4 endpoint, same one the official app uses).
    func vehicles(_ s: JeepSession) async throws -> [String] {
        let data = try await get("/v4/accounts/\(s.uid)/vehicles/", credentials: s)
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return [] }
        let raw: [[String: Any]]
        if let list = json as? [[String: Any]] {
            raw = list
        } else if let dict = json as? [String: Any], let list = dict["vehicles"] as? [[String: Any]] {
            raw = list
        } else {
            raw = []
        }
        return raw.compactMap { $0["vin"] as? String }
    }

    // MARK: - Vehicle reads

    func status(_ s: JeepSession, vin: String, version: String = "v3") async throws -> CloudStatus {
        let data = try await get("/\(version)/accounts/\(s.uid)/vehicles/\(vin)/status/", credentials: s)
        // The lock state is not in the typed model yet because its field name in
        // this payload has never been confirmed. Log the key paths (names only,
        // never values) so the real name can be read off a real vehicle instead
        // of guessed.
        await logKeyPathsOnce(data, label: "status")
        do {
            return try JSONDecoder().decode(CloudStatus.self, from: data)
        } catch {
            throw JeepCloudError.decoding("Response decoding failed")
        }
    }

    private var didLogPaths = false
    /// Cached lock lookup: avoids hitting two extra endpoints on every refresh.
    private struct CachedLock {
        let at: Date
        let account: String
        let vin: String
        let lock: String?
    }
    private var cached: CachedLock?

    private func logKeyPathsOnce(_ data: Data, label: String) async {
        guard !didLogPaths else { return }
        didLogPaths = true
        await logKeyPaths(data, label: label)
    }

    /// Where the lock state actually lives.
    ///
    /// Not in the v3 status payload (verified: no lock key of any kind there).
    /// The v1 remote status reports it per door, as
    /// `doors.{driver,passenger,leftRear,rightRear}.status == "LOCKED"`.
    /// Confirmed against the py-uconnect source that the retired backend used
    /// (`models.apply_remote_status`), not guessed.
    func lockState(_ s: JeepSession, vin: String) async -> String? {
        if let cached, cached.account == s.uid, cached.vin == vin, cached.at.timeIntervalSinceNow > -120 { return cached.lock }

        // Cheap first: older status versions may carry a lock field that v3
        // dropped. If one does, no vehicle wake is needed to know the truth.
        for version in ["v1", "v2"] {
            let path = "/\(version)/accounts/\(s.uid)/vehicles/\(vin)/status/"
            if let data = try? await get(path, credentials: s) {
                await logKeyPaths(data, label: "status:\(version)")
                if let raw = Self.findLockKey(in: data) {
                    cached = CachedLock(at: Date(), account: s.uid, vin: vin, lock: raw)
                    return raw
                }
            }
        }

        // The vehicle list carries a status snapshot on some vehicles, and the
        // security endpoints exist for others. Neither is documented for every
        // model year, so probe them and log what actually comes back.
        let extraPaths = [
            "/v4/accounts/\(s.uid)/vehicles/",
            "/v1/accounts/\(s.uid)/vehicles/\(vin)/svla/status/",
            "/v1/accounts/\(s.uid)/vehicles/\(vin)/theft/status/",
        ]
        for path in extraPaths {
            if let data = try? await get(path, credentials: s) {
                await logKeyPaths(data, label: "probe " + path)
                if let raw = Self.doorsLock(data) ?? Self.findLockKey(in: data) {
                    cached = CachedLock(at: Date(), account: s.uid, vin: vin, lock: raw)
                    return raw
                }
            } else {
                await JeepAPILogger.shared.probe("Vehicle response diagnostic")
            }
        }

        for version in ["v1", "v2"] {
            let path = "/\(version)/accounts/\(s.uid)/vehicles/\(vin)/remote/status/"
            do {
                let data = try await get(path, credentials: s)
                await logKeyPaths(data, label: "remote:\(version)")
                if let raw = Self.doorsLock(data) {
                    cached = CachedLock(at: Date(), account: s.uid, vin: vin, lock: raw)
                    return raw
                }
            } catch {
                await JeepAPILogger.shared.probe("Vehicle status diagnostic")
            }
        }
        await JeepAPILogger.shared.probe("Vehicle status diagnostic")
        cached = CachedLock(at: Date(), account: s.uid, vin: vin, lock: nil)
        return nil
    }

    /// Any key whose name contains "lock", at a bounded depth. Only the value of
    /// a lock-named key is read — nothing else in the payload is inspected.
    private static func findLockKey(in data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) else { return nil }
        func walk(_ value: Any, _ key: String, _ depth: Int) -> String? {
            guard depth < 6 else { return nil }
            let lowered = key.lowercased()
            if lowered.contains("lock") {
                if let str = value as? String, !str.isEmpty { return str.uppercased() }
                if let num = value as? NSNumber { return num.boolValue ? "LOCKED" : "UNLOCKED" }
            }
            if let dict = value as? [String: Any] {
                for (k, v) in dict {
                    if let hit = walk(v, k, depth + 1) { return hit }
                }
            } else if let arr = value as? [Any] {
                for v in arr {
                    if let hit = walk(v, key, depth + 1) { return hit }
                }
            }
            return nil
        }
        return walk(obj, "", 0)
    }

    /// Four doors, one answer: locked only when every door the vehicle reports
    /// says LOCKED; unlocked when any says UNLOCKED; nil when nothing is reported
    /// (a sleeping car must not read as unlocked).
    private static func doorsLock(_ data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let doors = obj["doors"] as? [String: Any] else { return nil }
        var states: [String] = []
        for key in ["driver", "passenger", "leftRear", "rightRear"] {
            if let status = (doors[key] as? [String: Any])?["status"] as? String {
                states.append(status.uppercased())
            }
        }
        guard !states.isEmpty else { return nil }
        if states.contains(where: { $0.contains("UNLOCKED") }) { return "UNLOCKED" }
        if states.allSatisfy({ $0.contains("LOCKED") }) { return "LOCKED" }
        return nil
    }

    /// Diagnostic: key paths of a JSON payload, capped, values never included.
    private func logKeyPaths(_ data: Data, label: String) async {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        var paths: [String] = []
        func walk(_ value: Any, _ path: String, _ depth: Int) {
            guard depth < 5, paths.count < 140 else { return }
            if let dict = value as? [String: Any] {
                for (k, child) in dict.sorted(by: { $0.key < $1.key }) {
                    walk(child, path.isEmpty ? k : path + "." + k, depth + 1)
                }
            } else if let arr = value as? [Any], let first = arr.first {
                walk(first, path + "[]", depth + 1)
            } else {
                paths.append(path)
            }
        }
        walk(obj, "", 0)
        await JeepAPILogger.shared.probe("Vehicle status diagnostic")
    }

    /// Vehicle attributes (nickname, model, colour, plate) as reported by the
    /// official app's own endpoint. Returned untyped on purpose: every field is
    /// optional upstream, and guessing a schema would fabricate values.
    func vehicleDetails(_ s: JeepSession, vin: String) async throws -> Data {
        // The gateway exposes vehicle attributes at several path shapes across
        // model years; the first one that answers is remembered.
        let candidates: [String] = detailsPath.map {
            $0.replacingOccurrences(of: "{uid}", with: s.uid)
              .replacingOccurrences(of: "{vin}", with: vin)
        }
        var lastError: Error = JeepCloudError.http(404)
        for path in candidates {
            do {
                let data = try await get(path, credentials: s)
                if detailsPath.first != path {
                    detailsPath.insert(path, at: 0)
                }
                return data
            } catch let e as JeepCloudError {
                lastError = e
                if case .http(404) = e { continue }
                throw e
            }
        }
        throw lastError
    }

    private var detailsPath: [String] = [
        // Verified working for this account: returns the vehicle's attributes.
        "/v1/vehicles/details/?vin={vin}",
        "/v1/accounts/{uid}/vehicles/{vin}/details/",
        "/v2/accounts/{uid}/vehicles/{vin}/details/",
    ]

    func location(_ s: JeepSession, vin: String) async throws -> CloudLocation {
        let data = try await get("/v1/accounts/\(s.uid)/vehicles/\(vin)/location/lastknown/", credentials: s)
        do {
            return try JSONDecoder().decode(CloudLocation.self, from: data)
        } catch {
            throw JeepCloudError.decoding("Response decoding failed")
        }
    }

    // MARK: - Capability probe

    /// One-shot survey of every endpoint the official client uses, so coverage
    /// for a specific account is measured rather than assumed. Results land in
    /// the app log as `PROBE <path> -> <code> <bytes>`.
    func probe(_ s: JeepSession, vin: String) async {
        let routes = [
            ["v2", "status", ""],
            ["v1", "status", ""],
            ["v1", "remote/status/", ""],
            ["v1", "theft/status/", ""],
            ["v1", "theft/alarm/", ""],
            ["v1", "vhr/", ""],
            ["v1", "nickname/", ""],
            ["v1", "preferences/", ""],
            ["v1", "subscription/", ""],
            ["v1", "recall/", ""],
            ["v1", "maintenance/history/", ""],
            ["v1", "svla/status/", ""],
            ["v1", "remote/custom/configurations/", ""],
            ["v1", "digitalglovebox/vehicleequipment/equipment/", ""],
            ["v2", "ecocoaching/get-trips/daily/", ""],
            ["v2", "ecocoaching/profiles/", ""],
            ["v2", "ecocoaching/suggestions/", ""],
            ["v2", "tripreport/trips/last/", ""],
            ["v2", "tripreport/settings/", ""],
            ["v3", "parentalcontrols/config/", ""]
        ]
        for r in routes { let version = r[0], route = r[1]
            // Routes carry their own trailing slash where the API expects one;
            // appending another produced "//" paths that the gateway rejected.
            let path = "/\(version)/accounts/\(s.uid)/vehicles/\(vin)/\(route)"
            do {
                _ = try await get(path, credentials: s)
                await JeepAPILogger.shared.probe("Vehicle operation diagnostic")
            } catch {
                await JeepAPILogger.shared.probe("Vehicle operation failed")
            }
        }
    }

    /// One-shot dump of the report endpoints so their shapes are known before
    /// any UI is written for them.
    func dumpReports(_ s: JeepSession, vin: String) async {
        let routes = ["recall/", "vhr/", "theft/status/", "maintenance/history/", "preferences/"]
        for r in routes {
            do {
                _ = try await get("/v1/accounts/\(s.uid)/vehicles/\(vin)/\(r)", credentials: s)
                await JeepAPILogger.shared.probe("Vehicle response diagnostic")
            } catch {
                await JeepAPILogger.shared.probe("Vehicle response diagnostic")
            }
        }
    }

}

extension JeepCloud {
    // MARK: - Dashboard assembly

    /// Builds the same payload shape the backend used to serve, straight from
    /// the vehicle API. Fields the vehicle does not report are left out rather
    /// than filled with plausible-looking zeros.
    func dashboard(_ s: JeepSession, vin: String) async throws -> JeepDashboard {
        async let statusTask = status(s, vin: vin)
        async let locationTask = location(s, vin: vin)

        let st = try await statusTask
        let loc = (try? await locationTask) ?? CloudLocation(
            latitude: nil, longitude: nil, timeStamp: nil, isLocationApprox: nil)

        // JeepDashboard models these containers as required while their members
        // are optional. An empty object means "the vehicle did not report it",
        // which keeps decoding honest instead of inventing zeros.
        var payload: [String: Any] = [
            "vin": vin,
            "lock": [:], "engine": [:], "odometer": [:], "range": [:],
            "fuel": [:], "battery": [:], "tires": [:], "temps": [:],
            "service": [:], "location": [:],
        ]

        if let ts = st.timestamp { payload["timestamp"] = ts }

        populateBasic(st, payload: &payload)
        await populateTelemetry(st, session: s, vin: vin, payload: &payload)
        populateTrips(st, location: loc, payload: &payload)
        await populateMaintenance(st, session: s, vin: vin, payload: &payload)
        await populateAlternate(st, session: s, vin: vin, payload: &payload)
        await populateCached(session: s, vin: vin, payload: &payload)

        let data = try JSONSerialization.data(withJSONObject: payload)
        do {
            return try JSONDecoder().decode(JeepDashboard.self, from: data)
        } catch {
            await JeepAPILogger.shared.log("Response decoding failed")
            throw JeepCloudError.decoding("Response decoding failed")
        }
    }

    private func populateBasic(_ st: CloudStatus, payload: inout [String: Any]) {
        // Everything below mirrors the shape the vehicle actually reports
        // (nested under vehicleInfo / evInfo), with values the car omits left
        // out rather than zero-filled.
        let info = st.vehicleInfo

        if let raw = info?.odometer?.odometer?.value, let km = Double(raw) {
            payload["odometer"] = ["km": km, "miles": km * 0.621371, "unit": "km"]
        }

        if let fuel = info?.fuel {
            var f: [String: Any] = ["type": "gas"]
            if let lvl = fuel.fuelAmountLevel { f["percent"] = lvl }
            payload["fuel"] = f

            // The vehicle sends the string "null" for unknown readings, and
            // sometimes omits distance-to-empty entirely; fall back to the
            // total range it does report.
            var totalKm = Double(fuel.distanceToEmpty?.value ?? "")
            if totalKm == nil || totalKm == 0 { totalKm = info?.totalRangeADA }
            // The EV block often carries the total range even when the fuel
            // block reports "null".
            if totalKm == nil || totalKm == 0 { totalKm = st.evInfo?.battery?.totalRange }
            if let km = totalKm, km > 0 {
                var r: [String: Any] = ["total_km": km, "total_miles": km * 0.621371]
                if let evKm = st.evInfo?.battery?.totalRange, evKm > 0 {
                    r["ev_km"] = evKm
                    r["ev_miles"] = evKm * 0.621371
                }
                payload["range"] = r
            }
        }

        var battery: [String: Any] = [:]
        if let soc = st.evInfo?.battery?.stateOfCharge { battery["soc"] = soc }
        if let volts = info?.batteryInfo?.batteryVoltage?.number { battery["voltage"] = volts }
        if let status = st.evInfo?.battery?.chargingStatus { battery["charging"] = status }
        if !battery.isEmpty { payload["battery"] = battery }

    }

    private func populateTelemetry(_ st: CloudStatus, session s: JeepSession, vin: String, payload: inout [String: Any]) async {
        let info = st.vehicleInfo
        // Lock state: this was never mapped, so the home pill could only ever
        // render "unknown" in builds that talk to Stellantis directly.
        if let raw = info?.doorLockStatus?.raw, !raw.isEmpty {
            payload["lock"] = ["locked": raw]
        } else if let raw = await lockState(s, vin: vin) {
            payload["lock"] = ["locked": raw]
        }

        if let ignition = st.evInfo?.ignitionStatus {
            payload["engine"] = ["ignition": ignition, "status": ignition,
                                 "running": ignition.uppercased() == "ON"]
        }

        // Tyre pressures arrive in kPa; the UI works in PSI.
        if let tyres = info?.tyrePressure, !tyres.isEmpty {
            var t: [String: Any] = [:]
            for tyre in tyres {
                guard let raw = tyre.pressure?.value, let kpa = Double(raw) else { continue }
                let psi = kpa * 0.1450377377
                switch tyre.type?.uppercased() {
                case "FL": t["fl"] = psi
                case "FR": t["fr"] = psi
                case "RL": t["rl"] = psi
                case "RR": t["rr"] = psi
                default: break
                }
            }
            if !t.isEmpty { payload["tires"] = t }
        }

        var temps: [String: Any] = [:]
        // -40 is the sensor's "unavailable" sentinel; never show it as a reading.
        if let c = info?.enginewatertemp, c > -30 { temps["coolant"] = c }
        if let o = info?.engineoiltemperature, o > -30 { temps["oil"] = o }
        if let raw = info?.transmissiontemperature, let tr = Double(raw), tr > -30 { temps["transmission"] = tr }
        if !temps.isEmpty { payload["temps"] = temps }

    }

    private func populateTrips(_ st: CloudStatus, location loc: CloudLocation, payload: inout [String: Any]) {
        let info = st.vehicleInfo
        // Trips the vehicle itself records; these drive the Energy and History
        // tabs now that the old backend is gone.
        var trips: [[String: Any]] = []
        var electricKm = 0.0
        var hybridKm = 0.0
        var totalKm = 0.0
        if let raw = info?.tripsInfo?.trips {
            for trip in raw {
                let total = Double(trip.totalDistance?.value ?? "") ?? 0
                let electric = Double(trip.totalElectricDistance?.value ?? "") ?? 0
                let hybrid = Double(trip.totalHybridDistance?.value ?? "") ?? 0
                totalKm += total; electricKm += electric; hybridKm += hybrid
                trips.append([
                    "name": trip.name ?? "",
                    "distance_km": total,
                    "electric_km": electric,
                    "hybrid_km": hybrid,
                ])
            }
            if !trips.isEmpty { payload["trips"] = trips }
        }

        var insights: [String: Any] = [:]
        if totalKm > 0 {
            insights["electric_score"] = [
                "percent_electric": electricKm / totalKm * 100,
                "electric_km": electricKm,
                "hybrid_km": hybridKm,
                "total_km": totalKm,
            ]
        }
        if let ev = st.evInfo?.battery {
            var charge: [String: Any] = [:]
            if let soc = ev.stateOfCharge { charge["soc"] = soc }
            if let l1 = ev.timeToFullyChargeL1 { charge["minutes_l1"] = l1 }
            if let l2 = ev.timeToFullyChargeL2 { charge["minutes_l2"] = l2 }
            if !charge.isEmpty { insights["charge"] = charge }

            var idle: [String: Any] = [:]
            if let plugged = ev.plugInStatus { idle["active"] = plugged }
            if let soc = ev.stateOfCharge { idle["ev_soc"] = soc }
            if !idle.isEmpty { insights["idle"] = idle }
        }
        if !insights.isEmpty { payload["insights"] = insights }

        var service: [String: Any] = [:]
        if let level = info?.oilLevel?.oilLevel { service["oilLevel"] = level }
        if !service.isEmpty { payload["service"] = service }

        var location: [String: Any] = [:]
        if let lat = loc.latitude, let lon = loc.longitude {
            location["lat"] = lat
            location["lon"] = lon
        }
        if let t = loc.timeStamp { location["timestamp"] = t }
        if let approx = loc.isLocationApprox { location["approx"] = approx }
        if !location.isEmpty { payload["location"] = location }

    }

    private func populateMaintenance(_ st: CloudStatus, session s: JeepSession, vin: String, payload: inout [String: Any]) async {
        let info = st.vehicleInfo
        // Lock state is not part of this payload; remote/status answers empty for
        // this VIN family, so it stays omitted rather than guessed.
        // Maintenance history is a working endpoint for this account; it feeds
        // the Plan tab, which previously had no data source in public builds.
        if let maint = try? await requestJSON("/v1/accounts/\(s.uid)/vehicles/\(vin)/maintenance/history/", credentials: s) {
            var m: [String: Any] = [:]
            if let items = maint["serviceHistory"] as? [[String: Any]],
               let last = items.first, let odo = last["odometer"] as? String,
               let km = Double(odo) {
                // Report the distance since the most recent recorded service.
                m["last_service_km"] = km
                m["last_service_mi"] = km * 0.621371
            }
            if let raw = info?.oilLevel?.oilLevel {
                m["oil_life_pct"] = raw
                m["due_soon"] = raw < 20
            }
            if !m.isEmpty {
                var merged = (payload["insights"] as? [String: Any]) ?? [:]
                merged["maintenance"] = m
                payload["insights"] = merged
            }
        }

        // Prefetch the details payload so the Profile tab opens with real values.
        if let raw = try? await get("/v1/vehicles/details/?vin=\(vin)", credentials: s) {
            cachedDetails = String(data: raw, encoding: .utf8)
        }

    }

    private func populateAlternate(_ st: CloudStatus, session s: JeepSession, vin: String, payload: inout [String: Any]) async {
        // v3 sometimes returns "null" for range/odometer/trips while v2 still
        // carries them, so a missing value is retried once against v2.
        let rangeEmpty = (payload["range"] as? [String: Any])?.isEmpty ?? true
        let odoEmpty = (payload["odometer"] as? [String: Any])?.isEmpty ?? true
        let tripsEmpty = (payload["trips"] as? [[String: Any]])?.allSatisfy {
            ($0["distance_km"] as? Double ?? 0) == 0
        } ?? true
        if rangeEmpty || odoEmpty || tripsEmpty,
           let alternate = try? await status(s, vin: vin, version: "v2") {
            let altInfo = alternate.vehicleInfo
            if odoEmpty, let raw = altInfo?.odometer?.odometer?.value, let km = Double(raw), km > 0 {
                payload["odometer"] = ["km": km, "miles": km * 0.621371, "unit": "km"]
            }
            if rangeEmpty {
                var km = Double(altInfo?.fuel?.distanceToEmpty?.value ?? "")
                if km == nil || km == 0 { km = altInfo?.totalRangeADA }
                if km == nil || km == 0 { km = alternate.evInfo?.battery?.totalRange }
                if let km, km > 0 {
                    var r: [String: Any] = ["total_km": km, "total_miles": km * 0.621371]
                    if let evKm = alternate.evInfo?.battery?.totalRange, evKm > 0 {
                        r["ev_km"] = evKm
                        r["ev_miles"] = evKm * 0.621371
                    }
                    payload["range"] = r
                }
            }
            if tripsEmpty, let altTrips = altInfo?.tripsInfo?.trips, !altTrips.isEmpty {
                var rows: [[String: Any]] = []
                for trip in altTrips {
                    let total = Double(trip.totalDistance?.value ?? "") ?? 0
                    if total > 0 {
                        rows.append(["name": trip.name ?? "",
                                     "distance_km": total,
                                     "electric_km": Double(trip.totalElectricDistance?.value ?? "") ?? 0,
                                     "hybrid_km": Double(trip.totalHybridDistance?.value ?? "") ?? 0])
                    }
                }
                if !rows.isEmpty { payload["trips"] = rows }
            }
        }

    }

    private func populateCached(session s: JeepSession, vin: String, payload: inout [String: Any]) async {
        // The vehicle reports range only sometimes. Keep the last real reading
        // per VIN and surface it explicitly as last-known, never as live.
        // FIXED: Clean up old VIN cache keys to prevent unbounded growth.
        let cacheKey = s.uid + ":" + vin
        let cutoff = Date().addingTimeInterval(-30 * 86400).timeIntervalSince1970
        rangeCache = rangeCache.filter { ($0.value["at"] ?? 0) > cutoff }
        if let live = payload["range"] as? [String: Any], let km = live["total_km"] as? Double, km > 0 {
            rangeCache[cacheKey] = ["total_km": km,
                                    "ev_km": live["ev_km"] as? Double ?? 0,
                                    "at": Date().timeIntervalSince1970]
        } else if let cached = rangeCache[cacheKey],
                  let km = cached["total_km"], km > 0 {
            var r: [String: Any] = [
                "total_km": km,
                "total_miles": km * 0.621371,
                "cached_at": cached["at"] ?? 0,
            ]
            if let evKm = cached["ev_km"], evKm > 0 {
                r["ev_km"] = evKm
                r["ev_miles"] = evKm * 0.621371
            }
            payload["range"] = r
        }

        // Fallback: the health report carries odometer and tyre pressures even
        // when the live status payload returns "null" for them.
        let needsOdometer = (payload["odometer"] as? [String: Any])?.isEmpty ?? true
        let needsTyres = (payload["tires"] as? [String: Any])?.isEmpty ?? true
        if needsOdometer || needsTyres,
           let vhr = try? await requestJSON("/v1/accounts/\(s.uid)/vehicles/\(vin)/vhr/", credentials: s),
           let card = vhr["reportCard"] as? [String: Any],
           let items = card["items"] as? [[String: Any]] {
            var tyreValues: [String: Any] = [:]
            for item in items {
                let key = item["itemKey"] as? String ?? ""
                if needsOdometer, key == "odometer", let raw = item["value"] as? String,
                   let number = Double(raw), number > 0 {
                    let miles = number * 0.621371
                    payload["odometer"] = ["km": number, "miles": miles, "unit": "km"]
                }
                for sub in (item["items"] as? [[String: Any]] ?? []) {
                    let sk = sub["itemKey"] as? String ?? ""
                    guard let raw = sub["value"] as? String, let psi = Double(raw) else { continue }
                    // VHR reports tyre pressures directly in PSI.
                    if sk.hasSuffix("LF") { tyreValues["fl"] = psi }
                    if sk.hasSuffix("RF") { tyreValues["fr"] = psi }
                    if sk.hasSuffix("LR") { tyreValues["rl"] = psi }
                    if sk.hasSuffix("RR") && !sk.hasSuffix("RR2") { tyreValues["rr"] = psi }
                }
            }
            if needsTyres, !tyreValues.isEmpty { payload["tires"] = tyreValues }
        }

    }

    /// Wire name + API version for each app action, mirroring py-uconnect.
    struct WireCommand { let name: String; let version: String; let path: String }

    static func wireCommand(for action: JeepAction) -> WireCommand? {
        switch action {
        case .lock: return WireCommand(name: "RDL", version: "v1", path: "remote/")
        case .unlock: return WireCommand(name: "RDU", version: "v1", path: "remote/")
        case .start: return WireCommand(name: "REON", version: "v1", path: "remote/")
        case .stop: return WireCommand(name: "REOFF", version: "v1", path: "remote/")
        case .panic: return WireCommand(name: "HBLF", version: "v1", path: "remote/")
        case .hvacOn: return WireCommand(name: "ROHVACON", version: "v2", path: "remote/")
        case .hvacOff: return WireCommand(name: "ROHVACOFF", version: "v2", path: "remote/")
        case .preconditionOn: return WireCommand(name: "ROPRECOND", version: "v1", path: "remote/")
        case .vent: return WireCommand(name: "ACV", version: "v2", path: "remote/")
        case .liftgateUnlock: return WireCommand(name: "ROLIFTGATEUNLOCK", version: "v2", path: "remote/")
        case .trunkUnlock: return WireCommand(name: "ROTRUNKUNLOCK", version: "v2", path: "remote/")
        }
    }

    // MARK: - Commands

    /// Exchanges the user's account PIN for a short-lived PIN authorisation token.
    /// Verified against py-uconnect's wire traffic:
    ///   POST /v1/accounts/{uid}/ignite/pin/authenticate/   body {"pin": base64(pin)}
    func pinAuth(_ s: JeepSession, pin: String) async throws -> String {
        let b64 = Data(pin.utf8).base64EncodedString()
        let body = try JSONSerialization.data(withJSONObject: ["pin": b64])
        let data = try await post("/v1/accounts/\(s.uid)/\(JeepCloudEndpoint.sdp)/pin/authenticate/",
                                  body: body, credentials: s,
                                  base: JeepCloudEndpoint.mfaBase,
                                  apiKey: JeepCloudEndpoint.mfaKey)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw JeepCloudError.decoding("pin authenticate: unexpected body")
        }
        if let token = json["token"] as? String ?? json["pinAuth"] as? String {
            return token
        }
        throw JeepCloudError.http(401)
    }

    /// Sends a remote command. `apiVersion`/`path` mirror the official app:
    /// the classic eight use v1 `remote/`, everything else v2.
    func command(
        _ s: JeepSession,
        vin: String,
        name: String,
        apiVersion: String = "v1",
        path: String = "remote/",
        params: [String: Any]? = nil,
        pinAuthToken: String
    ) async throws -> String {
        var body: [String: Any] = ["command": name, "pinAuth": pinAuthToken]
        if let params { body["params"] = params }
        let payload = try JSONSerialization.data(withJSONObject: body)

        let data = try await post("/\(apiVersion)/accounts/\(s.uid)/vehicles/\(vin)/\(path)",
                                  body: payload, credentials: s)

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw JeepCloudError.decoding("command: unexpected body")
        }
        if let cid = json["correlationId"] as? String, !cid.isEmpty {
            return cid
        }
        let status = (json["responseStatus"] as? String) ?? (json["message"] as? String) ?? "rejected"
        throw JeepCloudError.decoding("command \(name): \(status)")
    }

    /// Polls an operation until it reaches a terminal state.
    /// Ask the car to upload a fresh status. This is the only mechanism that can
    /// see a lock change made with the physical key: the fob never tells the
    /// cloud, so the app must ask the vehicle to report.
    ///
    /// Costs a telematics wake, so it is user-initiated, never a background poll.
    @discardableResult
    func deepRefresh(_ s: JeepSession, vin: String, pinAuth: String) async -> Bool {
        // Vehicles advertise DEEPREFRESH or DEEPREFRESH2; the second is tried if
        // the first is rejected, matching how the official app falls back.
        let attempts: [(name: String, version: String)] = [("DEEPREFRESH", "v1"), ("DEEPREFRESH2", "v2")]
        for attempt in attempts {
            do {
                let cid = try await command(s, vin: vin, name: attempt.name,
                                            apiVersion: attempt.version, path: "ev/",
                                            pinAuthToken: pinAuth)
                let op = await awaitOperation(s, vin: vin, correlationId: cid, timeout: 30)
                await JeepAPILogger.shared.probe("Vehicle refresh diagnostic")
                if op.state == "success" { return true }
            } catch {
                await JeepAPILogger.shared.probe("Vehicle refresh diagnostic")
            }
        }
        return false
    }

    func awaitOperation(_ s: JeepSession, vin: String, correlationId: String,
                        timeout: TimeInterval = 40) async -> (state: String, detail: String?) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            do {
                let data = try await get("/v1/accounts/\(s.uid)/vehicles/\(vin)/remote/\(correlationId)/status/",
                                         credentials: s)
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    let raw = ((json["status"] as? String) ?? (json["responseStatus"] as? String) ?? "").lowercased()
                    if ["success", "succeeded", "completed", "complete"].contains(raw) {
                        return ("success", nil)
                    }
                    if ["failure", "failed", "error", "rejected", "timeout"].contains(raw) {
                        return ("failed", (json["message"] as? String) ?? raw)
                    }
                }
            } catch {
                return ("unknown", String(describing: error))
            }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
        return ("pending", nil)
    }

    /// Signed GET returning raw bytes; callers parse off the actor so nothing
    /// non-Sendable crosses the isolation boundary.
    func data(_ path: String, session: JeepSession) async throws -> Data {
        try await get(path, credentials: session)
    }

    /// Signed GET decoded into a dictionary, for endpoints whose shape varies.
    /// The vehicle's own message feed (command results included).
    func notifications(_ s: JeepSession, vin: String) async throws -> [[String: Any]] {
        let json = try await requestJSON("/v1/accounts/\(s.uid)/vehicles/\(vin)/notifications/", credentials: s)
        for key in ["notifications", "messages", "items", "data"] {
            if let rows = json[key] as? [[String: Any]] { return rows }
        }
        return firstArrayOfObjects(in: json)
    }

    /// Payload shapes for these feeds vary by model year, so fall back to the
    /// first array of objects anywhere in the response instead of guessing keys.
    private func firstArrayOfObjects(in value: Any, depth: Int = 0) -> [[String: Any]] {
        guard depth < 4 else { return [] }
        if let rows = value as? [[String: Any]], !rows.isEmpty { return rows }
        if let dict = value as? [String: Any] {
            for key in dict.keys.sorted() {
                let found = firstArrayOfObjects(in: dict[key] as Any, depth: depth + 1)
                if !found.isEmpty { return found }
            }
        }
        return []
    }

    private func requestJSON(_ path: String, credentials s: JeepSession, base: String? = nil) async throws -> [String: Any] {
        let data = try await get(path, credentials: s, base: base)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private func post(_ path: String, body: Data, credentials s: JeepSession,
                      base: String = JeepCloudEndpoint.base,
                      apiKey: String = JeepCloudEndpoint.apiKey) async throws -> Data {
        guard let url = URL(string: base + path) else { throw JeepCloudError.http(0) }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = body

        var headers = accountHeaders()
        headers["x-api-key"] = apiKey
        let signed = SigV4.headers(method: "POST", url: url, body: body,
                                   region: JeepCloudEndpoint.region,
                                   service: JeepCloudEndpoint.service,
                                   credentials: s.credentials,
                                   extra: headers)
        for (k, v) in signed { headers[k] = v }
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }

        await JeepAPILogger.shared.log("Vehicle request (POST)")
        let (data, response) = try await session.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        await JeepAPILogger.shared.log("Vehicle request (POST)")
        guard (200...299).contains(code) else {
            await JeepAPILogger.shared.log("Vehicle request (POST)")
            throw JeepCloudError.http(code)
        }
        return data
    }
}
