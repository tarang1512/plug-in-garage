import SwiftUI

/// Tabs rebuilt around what the vehicle actually reports on-device. Each tab
/// now owns its real subject: Energy = battery and charging, Plan = recalls and
/// servicing, History = trips and health. Empty states say so instead of showing
/// a permanent spinner or a zero that was never measured.

// MARK: - Energy

struct EnergyTabView: View {
    let dash: JeepDashboard?

    private var soc: Double? { dash?.battery.soc }
    private var charging: String? { dash?.battery.charging }
    private var plugged: Bool? { dash?.insights?.idle?.active }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                socCard
                rangeAndCharge
                if let score = dash?.insights?.electricScore {
                    EnergyRingCard(percent: score.percentElectric ?? 0,
                                   electricKm: score.electricKm ?? 0,
                                   hybridKm: score.hybridKm ?? 0)
                }
                TripSplitCard(trips: dash?.trips)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 96)
        }
    }

    private var socCard: some View {
        CardSurface(padding: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("High-voltage battery")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .tracking(0.6).textCase(.uppercase)
                    .foregroundStyle(Theme.textTertiary)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(soc.map { String(format: "%.0f%%", $0) } ?? "—")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(socColor)
                    if let text = chargingText {
                        Text(text)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(Theme.surfaceRaised))
                    }
                    Spacer()
                    if let plugged {
                        Label(plugged ? "Plugged in" : "Unplugged",
                              systemImage: plugged ? "bolt.fill" : "bolt.slash")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(plugged ? Theme.success : Theme.textTertiary)
                    }
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.surfaceRaised)
                        Capsule()
                            .fill(socColor)
                            .frame(width: max(3, geo.size.width * min(1, max(0, (soc ?? 0) / 100))))
                    }
                }
                .frame(height: 8)
            }
        }
    }

    private var rangeAndCharge: some View {
        HStack(spacing: 8) {
            MetricTile(icon: "road.lanes", title: "EV range",
                       value: miles(dash?.range.evMiles), tint: Theme.success)
            MetricTile(icon: "fuelpump.fill", title: "Total range",
                       value: miles(dash?.range.totalMiles), tint: Theme.accent)
            MetricTile(icon: "clock.fill", title: "To full (L2)",
                       value: minutes(dash?.insights?.charge?.minutesL2), tint: Theme.warning)
        }
    }

    private var socColor: Color {
        guard let soc else { return Theme.textTertiary }
        if soc < 15 { return Theme.danger }
        if soc < 40 { return Theme.warning }
        return Theme.success
    }

    private var chargingText: String? {
        guard let c = charging, !c.isEmpty, c.uppercased() != "NOT_CHARGING" else { return nil }
        return c.replacingOccurrences(of: "_", with: " ").capitalized
    }

    private func miles(_ v: Double?) -> String {
        guard let v, v > 0 else { return "—" }
        return String(format: "%.0f mi", v)
    }

    private func minutes(_ v: Double?) -> String {
        guard let v, v > 0 else { return "—" }
        return String(format: "%.0f min", v)
    }
}

// MARK: - Plan

struct PlanTabView: View {
    let dash: JeepDashboard?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                if let t = dash?.tires, (t.fl != nil || t.fr != nil || t.rl != nil || t.rr != nil) {
                    TyreDiagramCard(tires: t)
                }
                if let m = dash?.insights?.maintenance {
                    MaintenanceCard(maintenance: m)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 96)
        }
    }
}

// MARK: - History

struct HistoryTabView: View {
    let dash: JeepDashboard?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                LastDriveSection()
                TripHistoryCard(trips: dash?.trips)
                VehicleEventsSection()
                ConnectedServicesSection()
                PlanReportsSection()
                ServiceHistorySection()
                HealthSection()
                if let ins = dash?.insights, let history = ins.history,
                   (history.samples ?? 0) > 0 {
                    HStack(spacing: 8) {
                        MetricTile(icon: "calendar", title: "Days",
                                   value: "\(Int(history.days ?? 0))", tint: Theme.accent)
                        MetricTile(icon: "road.lanes", title: "Driven",
                                   value: String(format: "%.0f km", history.drivenKm ?? 0),
                                   tint: Theme.success)
                        MetricTile(icon: "thermometer.medium", title: "Coolant",
                                   value: String(format: "%.0f°", history.avgCoolantC ?? 0),
                                   tint: Theme.warning)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 96)
        }
    }
}

struct TripHistoryCard: View {
    let trips: [JeepDashboard.Trip]?

    private var items: [JeepDashboard.Trip] { trips ?? [] }

    var body: some View {
        CardSurface(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Trips")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Text(items.isEmpty ? "none reported" : "\(items.count) recorded")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
                if items.isEmpty || items.allSatisfy({ ($0.distanceKm ?? 0) == 0 }) {
                    Text("The vehicle has not reported trip distances yet.")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                } else {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, trip in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(trip.name?.isEmpty == false ? trip.name! : "Trip")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer()
                                Text(String(format: "%.0f km", trip.distanceKm ?? 0))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            let total = max(1, trip.distanceKm ?? 0)
                            let electric = (trip.electricKm ?? 0) / total
                            GeometryReader { geo in
                                HStack(spacing: 2) {
                                    Capsule().fill(Theme.success)
                                        .frame(width: max(2, geo.size.width * electric))
                                    Capsule().fill(Theme.warning.opacity(0.55))
                                }
                            }
                            .frame(height: 5)
                            HStack(spacing: 10) {
                                Label(String(format: "%.0f km electric", trip.electricKm ?? 0),
                                      systemImage: "bolt.fill")
                                    .foregroundStyle(Theme.success)
                                Label(String(format: "%.0f km hybrid", trip.hybridKm ?? 0),
                                      systemImage: "fuelpump.fill")
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                        }
                        if trip.name != items.last?.name { Divider().overlay(Theme.hairline) }
                    }
                }
            }
        }
    }
}
