import SwiftUI

// MARK: - Vehicle events
//
// The vehicle's own notification feed is a real event log: remote commands the
// cloud accepted, deep refreshes, charging events. The app was discarding it.
// Proven on the live API: 250 events, eventName values RDL/RDU/REON/REOFF/
// DEEPREFRESH/CCSEV/EVNOT/CNOW/VF.

struct VehicleEvent: Identifiable, Sendable {
    let id: String
    let at: Date
    let name: String

    /// Plain-language label. Unknown names are shown as-is rather than hidden,
    /// so a new cloud event type is visible instead of silently dropped.
    var label: String {
        switch name.uppercased() {
        case "RDL": return "Doors locked"
        case "RDU": return "Doors unlocked"
        case "REON": return "Remote start"
        case "REOFF": return "Remote stop"
        case "HBLF": return "Lights and horn"
        case "DEEPREFRESH": return "Status refresh requested"
        case "CCSEV": return "Charging schedule"
        case "CNOW": return "Charging started"
        case "EVNOT": return "EV notification"
        case "VF": return "Location refresh"
        case "ROHVACON": return "Climate on"
        case "ROHVACOFF": return "Climate off"
        default: return name
        }
    }

    var symbol: String {
        switch name.uppercased() {
        case "RDL": return "lock.fill"
        case "RDU": return "lock.open.fill"
        case "REON": return "fanblades.fill"
        case "REOFF": return "fanblades.slash.fill"
        case "CNOW", "CCSEV": return "bolt.car.fill"
        case "VF": return "location.fill"
        default: return "dot.radiowaves.left.and.right"
        }
    }
}

struct VehicleEventsCard: View {
    let events: [VehicleEvent]
    var failed: Bool = false

    var body: some View {
        CardSurface(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Vehicle events")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .tracking(0.6).textCase(.uppercase)
                    .foregroundStyle(Theme.textTertiary)

                if events.isEmpty {
                    Text(failed
                         ? "Couldn't load the vehicle's event feed."
                         : "No events reported by the vehicle yet.")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                } else {
                    ForEach(events.prefix(8)) { e in
                        HStack(spacing: 8) {
                            Image(systemName: e.symbol)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                                .frame(width: 14)
                            Text(e.label)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                            Spacer(minLength: 6)
                            Text(Self.age(e.at))
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                }
            }
        }
    }

    static func age(_ date: Date) -> String {
        let s = Date().timeIntervalSince(date)
        if s < 60 { return "just now" }
        if s < 3600 { return "\(Int(s / 60))m ago" }
        if s < 86_400 { return "\(Int(s / 3600))h ago" }
        return "\(Int(s / 86_400))d ago"
    }
}

struct VehicleEventsSection: View {
    @State private var events: [VehicleEvent] = []
    @State private var failed = false
    @State private var loaded = false

    var body: some View {
        VehicleEventsCard(events: events, failed: failed)
            .task {
                guard !loaded else { return }
                loaded = true
                do { events = try await VehicleReports.events() } catch { failed = true }
            }
    }
}

// MARK: - Connected services
//
// The vehicle list reports 135 services with vehicleCapable/serviceEnabled per
// service. That is the authoritative answer to "what can this car do", and the
// app never showed it.

struct VehicleService: Identifiable, Sendable {
    let id: String
    let enabled: Bool

    /// Human names for the services that matter to a driver. Unknown codes stay
    /// visible — an unexplained code is more honest than a hidden one.
    var label: String {
        switch id {
        case "RDL": return "Remote door lock"
        case "RDU": return "Remote door unlock"
        case "REON": return "Remote engine start"
        case "REOFF": return "Remote engine stop"
        case "HBLF": return "Lights and horn"
        case "DEEPREFRESH": return "Deep status refresh"
        case "SVLA", "SVLAAPP": return "Stolen vehicle assistance"
        case "VHS", "VHSG": return "Vehicle health"
        case "VF": return "Location refresh"
        case "ORP", "ORPPLUS": return "Owner's reference"
        case "CNOW": return "Start charging"
        case "CSL": return "Charging schedule"
        case "EVNOT": return "EV notifications"
        case "TA": return "Theft alarm"
        default: return id
        }
    }
}

struct ConnectedServicesCard: View {
    let services: [VehicleService]
    var failed: Bool = false
    @State private var showAll = false

    private var shown: [VehicleService] {
        let enabled = services.filter { $0.enabled }
        return showAll ? enabled : Array(enabled.prefix(8))
    }

    var body: some View {
        CardSurface(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Connected services")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    if !services.isEmpty {
                        Text("\(services.filter { $0.enabled }.count) enabled")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.success)
                    }
                }

                if services.isEmpty {
                    Text(failed ? "Couldn't load the vehicle's services."
                                : "No services reported for this vehicle.")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                } else {
                    ForEach(shown) { s in
                        HStack(spacing: 8) {
                            Circle().fill(Theme.success).frame(width: 5, height: 5)
                            Text(s.label)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                            Spacer(minLength: 6)
                            if !s.enabled {
                                Text("off")
                                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }
                    }
                    if services.filter({ $0.enabled }).count > 8 {
                        Button(showAll ? "Show less" : "Show all") {
                            withAnimation(Theme.smooth) { showAll.toggle() }
                        }
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.accent)
                    }
                }
            }
        }
    }
}

struct ConnectedServicesSection: View {
    @State private var services: [VehicleService] = []
    @State private var failed = false
    @State private var loaded = false

    var body: some View {
        ConnectedServicesCard(services: services, failed: failed)
            .task {
                guard !loaded else { return }
                loaded = true
                do { services = try await VehicleReports.services() } catch { failed = true }
            }
    }
}
