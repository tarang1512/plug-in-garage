import SwiftUI

// MARK: - Models

struct VehicleRecall: Identifiable, Sendable {
    let id: String
    let agencyId: String
    let status: String
    let type: String
    let title: String
    let detail: String?
    let repair: String?
    let letterURL: URL?

    var isOpen: Bool { status.uppercased() != "COMPLETE" }
}

struct ServiceVisit: Identifiable, Sendable {
    let id: String
    let date: Date?
    let description: String
    let dealer: String
    let odometer: String
}

struct HealthItem: Identifiable, Sendable {
    let id: String
    let label: String
    let value: String
}

// MARK: - Fetcher

enum ReportError: LocalizedError {
    case noSession
    var errorDescription: String? { "Sign in again to load this report." }
}

enum VehicleReports {
    /// The cloud actor hands back raw bytes: dictionaries are not Sendable.
    static func fetch(_ path: String, _ session: JeepSession) async throws -> [String: Any] {
        let raw = try await JeepCloud.shared.data(path, session: session)
        return (try? JSONSerialization.jsonObject(with: raw) as? [String: Any]) ?? [:]
    }

    /// Reports run in the background of a tab switch, when the hourly Cognito
    /// credentials may already have lapsed. Without renewing first every report
    /// silently returned empty, and the UI read that as "nothing on record" —
    /// a false claim rather than a load failure.
    static func activeSession() async -> JeepSession? {
        if let fresh = JeepAuth.storedSession() { return fresh }
        guard let stale = JeepAuth.storedAnySession(),
              let renewed = await JeepAuth.shared.refreshIfPossible(stale) else { return nil }
        return renewed
    }

    static func recalls() async throws -> [VehicleRecall] {
        if DemoMode.isActive { return demoRecalls }
        guard LoginGate.required else { return [] }
        guard let s = await activeSession() else { throw ReportError.noSession }
        do {
            let vins = try await JeepCloud.shared.vehicles(s)
            guard let vin = vins.first else { return [] }
            let dict = try await fetch("/v1/accounts/\(s.uid)/vehicles/\(vin)/recall/", s)
            let rows = dict["recallDetails"] as? [[String: Any]] ?? []
            await JeepAPILogger.shared.log("recalls rows: \(rows.count)")
            return rows.compactMap { r in
                guard let campaign = r["fcaCampaignId"] as? String else { return nil }
                return VehicleRecall(
                    id: campaign,
                    agencyId: r["agencyCampaignId"] as? String ?? "",
                    status: r["campaignStatus"] as? String ?? "",
                    type: r["campaignType"] as? String ?? "Recall",
                    title: r["campaignDesc"] as? String ?? "Recall \(campaign)",
                    detail: r["conditionAndRisk"] as? String,
                    repair: r["repairDescription"] as? String,
                    letterURL: (r["ownerLetterUrl"] as? String).flatMap(URL.init(string:)))
            }
        } catch {
            await JeepAPILogger.shared.log("recalls error: \(error.localizedDescription)")
            throw error
        }
    }

    /// Full telemetry for the most recent completed drive. The list endpoint is
    /// broken upstream (502 from Stellantis' proxy) but `/trips/last/` answers.
    static func lastDrive() async -> LastDrive? {
        if DemoMode.isActive {
            // Sample drive so App Review and screenshots show the card populated.
            return LastDrive(distanceMiles: 4.0, durationSeconds: 565, topSpeedMph: 69,
                             averageSpeedMph: 26, electricPercent: 62, idleSeconds: 119,
                             hardBraking: 1, hardAcceleration: 0, hardCornering: 0,
                             startedAt: Date().addingTimeInterval(-5400),
                             from: "1303 Centennial Ave, Piscataway",
                             to: "722 Silverton Place, Piscataway")
        }
        guard LoginGate.required, let s = await activeSession() else { return nil }
        do {
            let vins = try await JeepCloud.shared.vehicles(s)
            guard let vin = vins.first else { return nil }
            let data = try await JeepCloud.shared.data(
                "/v2/accounts/\(s.uid)/vehicles/\(vin)/tripreport/trips/last/", session: s)
            return try LastDriveDecoding.from(data)
        } catch {
            await JeepAPILogger.shared.log("last drive error: \(error.localizedDescription)")
            return nil
        }
    }

    /// The vehicle's notification feed, newest first. Real events the cloud
    /// recorded (remote commands, deep refreshes, charging), previously unused.
    static func events() async throws -> [VehicleEvent] {
        if DemoMode.isActive { return demoEvents }
        guard LoginGate.required else { return [] }
        guard let s = await activeSession() else { throw ReportError.noSession }
        let vins = try await JeepCloud.shared.vehicles(s)
        guard let vin = vins.first else { return [] }
        // Raw bytes, not [[String: Any]]: Swift 6 forbids handing a
        // non-Sendable dictionary across the actor boundary.
        let raw = try await JeepCloud.shared.data(
            "/v1/accounts/\(s.uid)/vehicles/\(vin)/notifications/", session: s)
        let obj = try JSONSerialization.jsonObject(with: raw)
        var rows: [[String: Any]] = []
        if let dict = obj as? [String: Any] {
            for key in ["notifications", "messages", "items", "data"] {
                if let list = dict[key] as? [[String: Any]] { rows = list; break }
                if let inner = dict[key] as? [String: Any],
                   let list = inner["items"] as? [[String: Any]] { rows = list; break }
            }
        } else if let list = obj as? [[String: Any]] {
            rows = list
        }
        var out: [VehicleEvent] = []
        for r in rows {
            guard let name = r["eventName"] as? String else { continue }
            let ms = (r["timestamp"] as? Double) ?? Double(r["timestamp"] as? Int ?? 0)
            guard ms > 0 else { continue }
            let id = (r["id"] as? String) ?? UUID().uuidString
            out.append(VehicleEvent(id: id, at: Date(timeIntervalSince1970: ms / 1000), name: name))
        }
        return out.sorted { $0.at > $1.at }
    }

    /// vehicleCapable / serviceEnabled per service, straight from the vehicle list.
    static func services() async throws -> [VehicleService] {
        if DemoMode.isActive { return demoDemoServices }
        guard LoginGate.required else { return [] }
        guard let s = await activeSession() else { throw ReportError.noSession }
        let data = try await JeepCloud.shared.data("/v4/accounts/\(s.uid)/vehicles/", session: s)
        let obj = try JSONSerialization.jsonObject(with: data)
        let list: [[String: Any]]
        if let direct = obj as? [[String: Any]] {
            list = direct
        } else if let dict = obj as? [String: Any], let vs = dict["vehicles"] as? [[String: Any]] {
            list = vs
        } else {
            return []
        }
        guard let first = list.first, let rows = first["services"] as? [[String: Any]] else { return [] }
        return rows.compactMap { r in
            guard let name = r["service"] as? String else { return nil }
            let enabled = (r["serviceEnabled"] as? Bool) ?? false
            let capable = (r["vehicleCapable"] as? Bool) ?? false
            guard capable else { return nil }
            return VehicleService(id: name, enabled: enabled)
        }
        .sorted { $0.id < $1.id }
    }

    private static var demoEvents: [VehicleEvent] {
        [VehicleEvent(id: "demo1", at: Date().addingTimeInterval(-600), name: "RDL"),
         VehicleEvent(id: "demo2", at: Date().addingTimeInterval(-3600), name: "DEEPREFRESH")]
    }

    private static var demoDemoServices: [VehicleService] {
        ["RDL", "RDU", "REON", "REOFF", "HBLF", "DEEPREFRESH", "VHS"]
            .map { VehicleService(id: $0, enabled: true) }
    }

    static func serviceHistory() async throws -> [ServiceVisit] {
        if DemoMode.isActive { return [] }
        guard LoginGate.required else { return [] }
        guard let s = await activeSession() else { throw ReportError.noSession }
        do {
            let vins = try await JeepCloud.shared.vehicles(s)
            guard let vin = vins.first else { return [] }
            let dict = try await fetch("/v1/accounts/\(s.uid)/vehicles/\(vin)/maintenance/history/", s)
            let rows = dict["serviceHistory"] as? [[String: Any]] ?? []
            await JeepAPILogger.shared.log("serviceHistory rows: \(rows.count) keys: \(dict.keys.sorted())")
            return rows.enumerated().compactMap { index, r in
                let ms = r["date"] as? Double
                return ServiceVisit(
                    id: "\(index)-\(ms ?? 0)",
                    date: ms.map { Date(timeIntervalSince1970: $0 / 1000) },
                    description: r["description"] as? String ?? "Service",
                    dealer: r["dealer"] as? String ?? "",
                    odometer: r["odometer"] as? String ?? "")
            }
        } catch {
            await JeepAPILogger.shared.log("service history error: \(error.localizedDescription)")
            throw error
        }
    }

    /// Vehicle health report, flattened to the warnings that matter. Values of
    /// "null" or 0 mean the lamp is off, so only non-zero states are listed.
    static func health() async throws -> (odometer: String?, warnings: [HealthItem]) {
        if DemoMode.isActive { return (nil, []) }
        guard LoginGate.required else { return (nil, []) }
        guard let s = await activeSession() else { throw ReportError.noSession }
        do {
            let vins = try await JeepCloud.shared.vehicles(s)
            guard let vin = vins.first else { return (nil, []) }
            let dict = try await fetch("/v1/accounts/\(s.uid)/vehicles/\(vin)/vhr/", s)
            guard let card = dict["reportCard"] as? [String: Any],
                  let items = card["items"] as? [[String: Any]] else { return (nil, []) }
            var odo: String?
            var warnings: [HealthItem] = []
            for item in items {
                let key = item["itemKey"] as? String ?? ""
                if key == "odometer", let v = item["value"] as? String { odo = v }
                if let nested = item["items"] as? [[String: Any]] {
                    for sub in nested {
                        let sk = sub["itemKey"] as? String ?? ""
                        let value = (sub["value"] as? String) ?? ""
                        if sk.hasPrefix("tirePressure") { continue }
                        if value.isEmpty || value == "null" || value == "0" || value == "0.0" { continue }
                        warnings.append(HealthItem(id: sk, label: Self.label(for: sk), value: value))
                    }
                }
            }
            return (odo, warnings)
        } catch {
            await JeepAPILogger.shared.log("vhr error: \(error.localizedDescription)")
            throw error
            return (nil, [])
        }
    }

    private static func label(for key: String) -> String {
        switch key {
        case "ABSIndLampStatus": return "ABS"
        case "milLampStat": return "Check engine"
        case "brakeFluid": return "Brake fluid"
        case "checkFuelCap": return "Fuel cap"
        case "CHRGSystemFail": return "Charging system"
        case "ETCIndLampStatus": return "Electronic throttle"
        case "oilPressure": return "Oil pressure"
        case "engineCoolant": return "Coolant"
        case "airbagIndLamp": return "Airbag"
        case "TPMServiceWarningStatus": return "Tyre sensor"
        case "transOverTemp": return "Transmission temp"
        case "engineOilOverTemp": return "Oil temp"
        case "autoOilChange": return "Oil change due"
        default:
            return key.replacingOccurrences(of: "Status", with: "")
                      .replacingOccurrences(of: "IndLamp", with: "")
        }
    }

    private static let demoRecalls: [VehicleRecall] = [
        VehicleRecall(id: "01D", agencyId: "26V-328", status: "COMPLETE",
                      type: "Safety Recall",
                      title: "2022-2026 WL Door Airbag Pressure Sensor",
                      detail: "Software update to the Occupant Restraint Controller.",
                      repair: "FCA will reprogram the ORC.", letterURL: nil)
    ]
}

// MARK: - Views

struct RecallsCard: View {
    let recalls: [VehicleRecall]
    var failed: Bool = false
    @State private var expanded: String?

    var body: some View {
        CardSurface(padding: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Recalls")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .tracking(0.6).textCase(.uppercase)
                            .foregroundStyle(Theme.textTertiary)
                        Spacer()
                        Text(openCount == 0 ? "All complete" : "\(openCount) open")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(openCount == 0 ? Theme.success : Theme.danger)
                    }
                    ForEach(recalls) { r in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(r.isOpen ? Theme.danger : Theme.success)
                                    .frame(width: 5, height: 5)
                                Text(r.title)
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(expanded == r.id ? nil : 2)
                                Spacer(minLength: 4)
                                Text(r.agencyId.isEmpty ? r.id : r.agencyId)
                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            if expanded == r.id {
                                if let d = r.detail {
                                    Text(d)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(Theme.textTertiary)
                                }
                                if let repair = r.repair {
                                    Text(repair)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                if let url = r.letterURL {
                                    Link("Owner letter", destination: url)
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                                }
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(Theme.smooth) {
                                expanded = expanded == r.id ? nil : r.id
                            }
                        }
                        if r.id != recalls.last?.id { Divider().overlay(Theme.hairline) }
                    }
                    if recalls.isEmpty {
                        Text(failed
                             ? "Couldn't load recalls. Check your connection and reopen this tab."
                             : "No recalls on record for this vehicle.")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
    }

    private var openCount: Int { recalls.filter { $0.isOpen }.count }
}

struct ServiceHistoryCard: View {
    let visits: [ServiceVisit]
    var failed: Bool = false

    var body: some View {
        CardSurface(padding: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Service history")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    ForEach(visits.prefix(5)) { v in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(v.date.map { Self.df.string(from: $0) } ?? "—")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Theme.textSecondary)
                                Spacer()
                                if !v.odometer.isEmpty {
                                    Text("\(v.odometer) mi")
                                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                            Text(v.description)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Theme.textTertiary)
                                .lineLimit(2)
                            if !v.dealer.isEmpty {
                                Text(v.dealer)
                                    .font(.system(size: 9, weight: .medium, design: .rounded))
                                    .foregroundStyle(Theme.textTertiary.opacity(0.8))
                            }
                        }
                        if v.id != visits.prefix(5).last?.id { Divider().overlay(Theme.hairline) }
                    }
                    if visits.isEmpty {
                        Text(failed
                                 ? "Couldn't load service history. Check your connection and reopen this tab."
                                 : "No service records returned for this vehicle.")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
    }

    private static let df: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()
}

struct HealthCard: View {
    let odometer: String?
    let warnings: [HealthItem]
    var failed: Bool = false

    var body: some View {
        CardSurface(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Vehicle health")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Text(warnings.isEmpty ? "No warnings" : "\(warnings.count) warning\(warnings.count == 1 ? "" : "s")")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(warnings.isEmpty ? Theme.success : Theme.warning)
                }
                if let odo = odometer, !odo.isEmpty {
                    HStack {
                        Text("Odometer (report)")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                        Spacer()
                        Text(odo)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                ForEach(warnings) { w in
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.warning)
                        Text(w.label)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text(w.value)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                if warnings.isEmpty {
                    Text(failed
                         ? "Couldn't load the health report. Check your connection and reopen this tab."
                         : "All monitored systems report normal.")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }
}

// MARK: - Tab sections

/// Recalls and service history, loaded once per appearance.
struct PlanReportsSection: View {
    @State private var recalls: [VehicleRecall] = []
    @State private var failed = false
    @State private var loaded = false

    var body: some View {
        RecallsCard(recalls: recalls, failed: failed)
            .task {
                guard !loaded else { return }
                loaded = true
                do { recalls = try await VehicleReports.recalls() } catch { failed = true }
            }
    }
}

struct ServiceHistorySection: View {
    @State private var visits: [ServiceVisit] = []
    @State private var failed = false
    @State private var loaded = false

    var body: some View {
        ServiceHistoryCard(visits: visits, failed: failed)
            .task {
                guard !loaded else { return }
                loaded = true
                do { visits = try await VehicleReports.serviceHistory() } catch { failed = true }
            }
    }
}

struct HealthSection: View {
    @State private var odometer: String?
    @State private var warnings: [HealthItem] = []
    @State private var failed = false
    @State private var loaded = false

    var body: some View {
        HealthCard(odometer: odometer, warnings: warnings, failed: failed)
            .task {
                guard !loaded else { return }
                loaded = true
                do {
                    let result = try await VehicleReports.health()
                    odometer = result.odometer
                    warnings = result.warnings
                } catch { failed = true }
            }
    }
}
