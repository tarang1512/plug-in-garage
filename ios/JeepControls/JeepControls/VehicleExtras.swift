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
