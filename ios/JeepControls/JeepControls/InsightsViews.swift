import SwiftUI
import MapKit
import UIKit

// MARK: - Alerts

struct InlineAlert: View {
    let icon: String
    let text: String
    let tint: Color
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(Theme.Text.label)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: Theme.radiusTile, style: .continuous)
                .fill(tint.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusTile, style: .continuous)
                .strokeBorder(tint.opacity(0.30), lineWidth: 1)
        ).accessibilityElement(children: .combine)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: - Energy ring

struct EnergyRingCard: View {
    let percent: Double
    let electricKm: Double
    let hybridKm: Double

    @State private var shown: Double = 0
    private var pct: Double { max(0, min(100, percent)) }

    var body: some View {
        CardSurface(padding: 16) {
            VStack(spacing: 12) {
                HStack {
                    Text("Electric Score")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Text("lifetime")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }

                ZStack {
                    Circle()
                        .stroke(Theme.surfaceSunken, lineWidth: 16)
                    Circle()
                        .trim(from: 0, to: shown / 100)
                        .stroke(
                            AngularGradient(
                                colors: [Theme.success, Theme.accent, Theme.success],
                                center: .center),
                            style: StrokeStyle(lineWidth: 16, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: Theme.success.opacity(0.45), radius: 9)

                    VStack(spacing: 1) {
                        Text(String(format: "%.0f%%", shown))
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                            .contentTransition(.numericText())
                        Text("electric")
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                .frame(width: 146, height: 146)
                .padding(.vertical, 2)

                HStack(spacing: 0) {
                    splitStat("Electric", electricKm, Theme.success)
                    Rectangle().fill(Theme.hairlineStrong).frame(width: 1, height: 24)
                    splitStat("Hybrid", hybridKm, Theme.warning)
                }
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.1)) { shown = pct }
        }
        .onChange(of: percent) { _, v in
            withAnimation(.easeOut(duration: 0.9)) { shown = max(0, min(100, v)) }
        }
    }

    private func splitStat(_ label: String, _ km: Double, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(String(format: "%.0f km", km))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Charge cost

struct ChargeCostCard: View {
    let charge: JeepInsights.Charge

    var body: some View {
        CardSurface(padding: 14) {
            VStack(spacing: 11) {
                HStack {
                    Text("Next Charge")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Text(charge.charging?.replacingOccurrences(of: "_", with: " ").capitalized ?? "Idle")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }

                HStack(spacing: 0) {
                    stat(String(format: "%.1f kWh",
                                charge.kwhToFull ?? 0), "to full", Theme.accent)
                    Rectangle().fill(Theme.hairlineStrong).frame(width: 1, height: 26)
                    stat(String(format: "$%.2f",
                                charge.costToFull ?? 0), "cost", Theme.success)
                    Rectangle().fill(Theme.hairlineStrong).frame(width: 1, height: 26)
                    stat(minutes(charge.minutesL1), "L1", Theme.textSecondary)
                    Rectangle().fill(Theme.hairlineStrong).frame(width: 1, height: 26)
                    stat(minutes(charge.minutesL2), "L2", Theme.textSecondary)
                }
            }
        }
    }

    private func minutes(_ m: Double?) -> String {
        guard let m, m > 0 else { return "--" }
        let h = Int(m) / 60
        let mm = Int(m) % 60
        return h > 0 ? "\(h)h\(mm)m" : "\(mm)m"
    }

    private func stat(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Savings

struct SavingsBreakdown: View {
    let savings: JeepInsights.Savings?

    var body: some View {
        CardSurface(padding: 14) {
            VStack(spacing: 9) {
                HStack {
                    Text("Cost Breakdown")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                }
                row("Gas avoided", String(format: "$%.2f", savings?.gasCostAvoided ?? 0), Theme.success)
                Divider().overlay(Theme.hairline)
                row("Electricity", String(format: "−$%.2f", savings?.electricCost ?? 0), Theme.warning)
                Divider().overlay(Theme.hairline)
                HStack {
                    Text("Net saved")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(String(format: "$%.2f", savings?.netSaved ?? 0))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle((savings?.netSaved ?? 0) >= 0 ? Theme.success : Theme.danger)
                }
            }
        }
    }

    private func row(_ label: String, _ value: String, _ tint: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
        }
    }
}

// MARK: - Idle

struct IdleWatchCard: View {
    let idle: JeepInsights.Idle
    @State private var pulse = false
    private var flagged: Bool { idle.flag == true }

    var body: some View {
        CardSurface(padding: 13) {
            HStack(spacing: 11) {
                ZStack {
                    if flagged {
                        Circle().fill(Theme.danger.opacity(0.25))
                            .frame(width: 32, height: 32)
                            .scaleEffect(pulse ? 1.4 : 0.9)
                            .opacity(pulse ? 0 : 0.9)
                    }
                    Image(systemName: flagged ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(flagged ? Theme.danger : Theme.success)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 1) {
                    Text(flagged ? "Idling on gas" : "No idle waste")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text(idleText)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
            }
        }
        .onAppear {
            guard flagged, !UIAccessibility.isReduceMotionEnabled else { return }
            withAnimation(.easeOut(duration: 1.5).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }

    private var idleText: String {
        let mins = Int(idle.minutes ?? 0)
        if flagged { return "Engine \(mins) min • battery \(Int(idle.evSoc ?? 0))%" }
        return mins > 0 ? "Engine on \(mins) min" : "Engine off"
    }
}

// MARK: - Maintenance

struct MaintenanceCard: View {
    let maintenance: JeepInsights.Maintenance

    var body: some View {
        CardSurface(padding: 14) {
            VStack(spacing: 10) {
                HStack {
                    Text("Maintenance")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    if maintenance.dueSoon == true {
                        Text("DUE SOON")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.warning)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(Theme.warning.opacity(0.15)))
                    }
                }

                if let oil = maintenance.oilLifePct {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("Oil life")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Text("\(Int(oil))%")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(oil < 20 ? Theme.danger : Theme.success)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.surfaceSunken)
                                Capsule()
                                    .fill(oil < 20 ? Theme.danger : Theme.success)
                                    .frame(width: geo.size.width * CGFloat(min(100, oil) / 100))
                            }
                        }
                        .frame(height: 5)
                    }
                }

                if let mi = maintenance.distanceMi {
                    HStack {
                        Text("Until service")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text("\(Int(mi)) mi")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
        }
    }
}

// MARK: - Report card

struct ReportCardView: View {
    let card: JeepInsights.ReportCard

    var body: some View {
        CardSurface(padding: 16) {
            VStack(spacing: 12) {
                HStack {
                    Text("Monthly Report")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Text("\(Int(card.days ?? 30))d")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    reportLine("Electric", String(format: "%.0f%%", card.percentElectric ?? 0))
                    reportLine("Distance", String(format: "%.0f km", card.drivenKm ?? 0))
                    reportLine("Saved", String(format: "$%.0f", card.netSaved ?? 0))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func reportLine(_ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 54, alignment: .leading)
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
        }
    }
}

// MARK: - Charts

struct RangeSparkline: View {
    let points: [JeepInsights.SeriesPoint]

    private var values: [Double] { points.compactMap { $0.totalRangeKm } }

    var body: some View {
        CardSurface(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Range · 24h")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    if let last = values.last {
                        Text(String(format: "%.0f km", last))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.accent)
                    }
                }

                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    let minV = values.min() ?? 0
                    let maxV = values.max() ?? 1
                    let span = max(maxV - minV, 1)

                    ZStack {
                        Path { p in
                            guard values.count > 1 else { return }
                            p.move(to: CGPoint(x: 0, y: h))
                            for (i, v) in values.enumerated() {
                                let x = w * CGFloat(i) / CGFloat(values.count - 1)
                                let y = h - (CGFloat(v - minV) / CGFloat(span)) * (h - 8) - 4
                                p.addLine(to: CGPoint(x: x, y: y))
                            }
                            p.addLine(to: CGPoint(x: w, y: h))
                            p.closeSubpath()
                        }
                        .fill(LinearGradient(
                            colors: [Theme.accent.opacity(0.30), .clear],
                            startPoint: .top, endPoint: .bottom))

                        Path { p in
                            guard values.count > 1 else { return }
                            for (i, v) in values.enumerated() {
                                let x = w * CGFloat(i) / CGFloat(values.count - 1)
                                let y = h - (CGFloat(v - minV) / CGFloat(span)) * (h - 8) - 4
                                if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                            }
                        }
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                }
                .frame(height: 68)
            }
        }
    }
}

struct RangeDegradationCard: View {
    let deg: JeepInsights.RangeDegradation

    var body: some View {
        CardSurface(padding: 14) {
            VStack(spacing: 9) {
                HStack {
                    Text("Range Health")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Text("\(Int(deg.samples ?? 0)) samples")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
                HStack(spacing: 0) {
                    degStat("Current", String(format: "%.0f km", deg.currentKm ?? 0), Theme.success)
                    Rectangle().fill(Theme.hairlineStrong).frame(width: 1, height: 22)
                    degStat("Low", String(format: "%.0f km", deg.minKm ?? 0), Theme.warning)
                    Rectangle().fill(Theme.hairlineStrong).frame(width: 1, height: 22)
                    degStat("High", String(format: "%.0f km", deg.maxKm ?? 0), Theme.accent)
                }
            }
        }
    }

    private func degStat(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct BuildingHistoryCard: View {
    let samples: Int
    @State private var animate = false

    var body: some View {
        CardSurface(padding: 16) {
            VStack(spacing: 9) {
                ZStack {
                    Circle().stroke(Theme.surfaceSunken, lineWidth: 7)
                        .frame(width: 48, height: 48)
                    Circle().trim(from: 0, to: 0.3)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .frame(width: 48, height: 48)
                        .rotationEffect(.degrees(animate ? 360 : 0))
                        .animation(UIAccessibility.isReduceMotionEnabled
                                   ? nil
                                   : .linear(duration: 1.6).repeatForever(autoreverses: false),
                                   value: animate)
                }
                Text("Building history")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text("\(samples) sample\(samples == 1 ? "" : "s") recorded")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
        .onAppear { animate = true }
        .onDisappear { animate = false }  // FIXED: Stop animation when off-screen
    }
}

// MARK: - Tiles

struct MetricTileContent: View {
    let icon: String
    let title: String
    let value: String
    let tint: Color
    var chevron: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(tint)
                Spacer()
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText())
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(title)
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(RoundedRectangle(cornerRadius: Theme.radiusTile, style: .continuous)
            .fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusTile, style: .continuous)
            .strokeBorder(Theme.hairline, lineWidth: 1))
    }
}

struct MetricTile: View {
    let icon: String
    let title: String
    let value: String
    let tint: Color
    var body: some View {
        MetricTileContent(icon: icon, title: title, value: value, tint: tint)
    }
}

// MARK: - Map

struct LogSheet: View {
    let logs: String
    @Binding var isPresented: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(logs.isEmpty ? "(no logs)" : logs)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding().textSelection(.enabled)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Debug Logs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { isPresented = false }.foregroundStyle(Theme.accent)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Copy") { UIPasteboard.general.string = logs }.foregroundStyle(Theme.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
struct TripSplitCard: View {
    let trips: [JeepDashboard.Trip]?

    private var items: [JeepDashboard.Trip] { trips ?? [] }

    var body: some View {
        CardSurface(padding: 15) {
            VStack(spacing: 12) {
                HStack {
                    Text("Trip Split")
                        .font(Theme.Text.overline)
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Image(systemName: "battery.100.bolt")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.success)
                }

                if items.isEmpty {
                    Text("No trip data yet — shows when the vehicle reports totals.")
                        .font(Theme.Text.body)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    ForEach(items, id: \.name) { trip in
                        TripRow(trip: trip)
                    }
                }
            }
        }
    }
}

private struct TripRow: View {
    let trip: JeepDashboard.Trip

    private var electricKm: Double { trip.electricKm ?? 0 }
    private var hybridKm: Double { trip.hybridKm ?? 0 }
    private var totalKm: Double { trip.distanceKm ?? (electricKm + hybridKm) }
    private var evPct: Double { totalKm > 0 ? electricKm / totalKm : 0 }

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text(trip.name ?? "Trip")
                    .font(Theme.Text.label)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(String(format: "%.0f%% EV", evPct * 100))
                    .font(Theme.Text.label)
                    .foregroundStyle(Theme.success)
                Text(String(format: "%.0f km", totalKm))
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
            }

            HStack(spacing: 0) {
                Rectangle()
                    .fill(Theme.success)
                    .frame(width: nil, height: 8, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .leading) {
                        GeometryReader { geo in
                            Rectangle()
                                .fill(Theme.surfaceSunken)
                                .frame(width: geo.size.width * (1 - CGFloat(evPct)), height: 8)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
            }
            .cornerRadius(4)

            HStack {
                Label(String(format: "%.0f km EV", electricKm), systemImage: "bolt.fill")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.success)
                Spacer()
                Label(String(format: "%.0f km gas", hybridKm), systemImage: "fuelpump.fill")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.warning)
            }
        }
    }
}

// MARK: - Tire pressure card (wheels layout)

/// Tire pressure monitor — four clean ring gauges, one per wheel.
/// Each gauge fills to the wheel's pressure relative to a sane band and is
/// color-coded (green OK / amber low-high / red critical).
struct TirePressureCard: View {
    let tires: JeepDashboard.Tires?
    @State private var animate = false

    private func psi(_ v: Double?) -> String {
        guard let v else { return "--" }
        return String(format: "%.0f", v)
    }

    private func fill(_ v: Double?) -> Double {
        // Map the band 25..50 PSI onto gauge fill 0...1.
        guard let v else { return 0 }
        return min(1.0, max(0.0, (v - 25) / 25))
    }

    private func color(_ v: Double?) -> Color {
        guard let v else { return Theme.textTertiary }
        if v < 28 || v > 48 { return Theme.danger }
        if v < 31 || v > 44 { return Theme.warning }
        return Theme.success
    }

    /// Front axles at the top, rear at the bottom — like standing in front of the car.
    var body: some View {
        CardSurface(padding: 16) {
            VStack(spacing: 16) {
                HStack {
                    Label("Tire Pressure", systemImage: "circle.dashed")
                        .font(Theme.Text.overline)
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    gaugeStatus
                }

                // 2x2 grid of wheels.
                VStack(spacing: 18) {
                    HStack(spacing: 24) {
                        ring("FL", tires?.fl)
                        ring("FR", tires?.fr)
                    }
                    HStack(spacing: 24) {
                        ring("RL", tires?.rl)
                        ring("RR", tires?.rr)
                    }
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: 10) {
                    legendDot(Theme.success, "OK")
                    legendDot(Theme.warning, "Low / High")
                    legendDot(Theme.danger, "Critical")
                    Spacer()
                    Text("PSI")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.7)) { animate = true }
        }
    }

    private var gaugeStatus: some View {
        let vals = [tires?.fl, tires?.fr, tires?.rl, tires?.rr]
        let anyCritical = vals.compactMap { $0 }.contains { $0 < 28 || $0 > 48 }
        let anyWarn = vals.compactMap { $0 }.contains { ($0 >= 28 && $0 < 31) || ($0 > 44 && $0 <= 48) }
        let label = anyCritical ? "CRITICAL" : (anyWarn ? "CHECK" : "GOOD")
        let c = anyCritical ? Theme.danger : (anyWarn ? Theme.warning : Theme.success)
        return Text(label)
            .font(.system(size: 9, weight: .bold, design: .rounded))
            .foregroundStyle(c)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(c.opacity(0.15)))
    }

    private func ring(_ label: String, _ val: Double?) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(Theme.surfaceSunken, lineWidth: 6)
                Circle()
                    .trim(from: 0, to: animate ? CGFloat(fill(val)) : 0.01)
                    .stroke(
                        color(val),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(psi(val))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText())
                    Text(label)
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .frame(width: 78, height: 78)

            // Small tire icon marker.
            Image(systemName: "circle.fill")
                .font(.system(size: 5))
                .foregroundStyle(color(val))
        }
    }

    private func legendDot(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(c).frame(width: 7, height: 7)
            Text(t)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
        }
    }
}
