import SwiftUI

// MARK: - Freshness line
//
// Borrowed pattern from KeyConnect: the lock state and "how old is this?" are the
// two things a person actually wants from the Vehicle tab. The status pill row
// alone made the car look live even when the reading was hours old.

/// "Update from vehicle 2 min ago" — one honest line under the car status.
struct VehicleFreshnessLine: View {
    /// The vehicle's own report time. Accepts seconds or milliseconds.
    let timestamp: Double?
    /// Set when the value came from cache rather than a live call.
    var cached: Bool = false

    private var ageSeconds: Double? {
        guard let timestamp, timestamp > 0 else { return nil }
        let seconds = timestamp > 1_000_000_000_000 ? timestamp / 1000 : timestamp
        return max(0, Date().timeIntervalSince1970 - seconds)
    }

    private var text: String {
        guard let age = ageSeconds else { return "Freshness unknown" }
        if cached { return "Showing the last reading saved on this phone" }
        if age < 45 { return "Live from the vehicle" }
        if age < 3_600 { return "Update from vehicle \(Int(age / 60)) min ago" }
        if age < 86_400 { return "Update from vehicle \(Int(age / 3_600)) h ago" }
        return "Update from vehicle \(Int(age / 86_400)) d ago"
    }

    private var fresh: Bool {
        guard let age = ageSeconds, !cached else { return false }
        return age < 120
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(fresh ? Theme.success : Theme.textTertiary)
                .frame(width: 5, height: 5)
            Text(text)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
        }
        .accessibilityLabel(text)
    }
}

// MARK: - Tyre diagram
//
// KeyConnect shows pressures on a car silhouette with the low corner in red.
// Four bare numbers in a row made you translate "which one is front left?".

struct TyreDiagramCard: View {
    let tires: JeepDashboard.Tires?

    /// The app's own low-pressure threshold. This is NOT a manufacturer
    /// recommendation — the vehicle does not expose a per-axle spec, so the
    /// label must not claim one.
    private let targetPsi: Double = 32

    private var values: [Double?] { [tires?.fl, tires?.fr, tires?.rl, tires?.rr] }
    private var anyCritical: Bool { values.compactMap { $0 }.contains { $0 < 28 } }
    private var anyLow: Bool { values.compactMap { $0 }.contains { $0 < targetPsi } }

    private var statusText: String {
        if anyCritical { return "CRITICAL" }
        if anyLow { return "LOW" }
        return "OK"
    }
    private var statusColor: Color {
        if anyCritical { return Theme.danger }
        if anyLow { return Theme.warning }
        return Theme.success
    }

    var body: some View {
        CardSurface(padding: 16) {
            VStack(spacing: 10) {
                HStack {
                    Text("Tyre pressure")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Text(statusText)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(statusColor)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(statusColor.opacity(0.15)))
                }

                ZStack {
                    carSilhouette
                        .frame(width: 66, height: 108)

                    VStack(spacing: 0) {
                        HStack {
                            corner("FL", tires?.fl, align: .leading)
                            Spacer(minLength: 0)
                            corner("FR", tires?.fr, align: .trailing)
                        }
                        Spacer(minLength: 0)
                        HStack {
                            corner("RL", tires?.rl, align: .leading)
                            Spacer(minLength: 0)
                            corner("RR", tires?.rr, align: .trailing)
                        }
                    }
                    .frame(height: 108)
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 9))
                    Text("Target ≥ \(Int(targetPsi)) psi. The vehicle does not publish a per-axle spec, so this is an app threshold, not a manufacturer figure.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 9.5, weight: .regular, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private var carSilhouette: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Theme.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 1)
                )
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.surfaceSunken)
                    .frame(width: 40, height: 16)
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.surfaceSunken)
                    .frame(width: 40, height: 13)
            }
            .padding(.vertical, 22)
        }
    }

    private func corner(_ label: String, _ psi: Double?, align: HorizontalAlignment) -> some View {
        let low = (psi ?? 99) < targetPsi
        let critical = (psi ?? 99) < 28
        let tint: Color = psi == nil ? Theme.textTertiary : (critical ? Theme.danger : (low ? Theme.warning : Theme.textPrimary))
        return VStack(alignment: align, spacing: 1) {
            Text(label)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(psi.map { String(format: "%.0f", $0) } ?? "--")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
                    .contentTransition(.numericText())
                Text("psi")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(width: 84, alignment: align == .leading ? .leading : .trailing)
    }
}

// MARK: - Fuel bar

/// Percentage as a bar with the range right-aligned, so "80 %" and "500 km"
/// are one glance rather than two tiles.
struct FuelBarCard: View {
    let percent: Double?
    let rangeText: String?

    private var fraction: Double {
        guard let percent else { return 0 }
        return min(1, max(0, percent / 100))
    }

    private var tint: Color {
        guard let percent else { return Theme.textTertiary }
        if percent < 15 { return Theme.danger }
        if percent < 30 { return Theme.warning }
        return Theme.success
    }

    var body: some View {
        CardSurface(padding: 14) {
            VStack(spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "fuelpump.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.warning)
                    Text("Fuel level")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(percent.map { String(format: "%.0f %%", $0) } ?? "—")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText())
                    if let rangeText {
                        Text("/ \(rangeText)")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.surfaceSunken)
                        Capsule()
                            .fill(tint)
                            .frame(width: max(4, geo.size.width * fraction))
                    }
                }
                .frame(height: 8)
            }
        }
    }
}

// MARK: - Command progress
//
// A command takes seconds and the car answers asynchronously. Showing a ring
// with the verb ("Unlocking…") plus reassurance beats a silent tap.

extension JeepAction {
    /// Present-participle for the progress sheet.
    var progressTitle: String {
        switch self {
        case .lock: return "Locking doors"
        case .unlock: return "Unlocking doors"
        case .start: return "Starting the engine"
        case .stop: return "Stopping the engine"
        case .panic: return "Sounding the alarm"
        case .hvacOn: return "Starting climate"
        case .hvacOff: return "Stopping climate"
        case .liftgateUnlock: return "Opening the liftgate"
        case .trunkUnlock: return "Opening the trunk"
        case .preconditionOn: return "Preconditioning"
        case .vent: return "Venting windows"
        }
    }

    var progressSymbol: String {
        switch self {
        case .lock: return "lock.fill"
        case .unlock: return "lock.open.fill"
        case .start, .stop: return "fanblades.fill"
        case .panic: return "light.beacon.max.fill"
        case .hvacOn, .hvacOff: return "snowflake"
        case .liftgateUnlock, .trunkUnlock: return "car.side.rear.open"
        case .preconditionOn: return "bolt.car.fill"
        case .vent: return "wind"
        }
    }
}

struct CommandProgressOverlay: View {
    let action: JeepAction
    @State private var spin = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
                .transition(.opacity)

            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(Theme.surfaceSunken, lineWidth: 5)
                        .frame(width: 78, height: 78)
                    Circle()
                        .trim(from: 0, to: 0.25)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .frame(width: 78, height: 78)
                        .rotationEffect(.degrees(spin ? 360 : 0))
                    Image(systemName: action.progressSymbol)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                VStack(spacing: 4) {
                    Text("\(action.progressTitle)…")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Remote functions may take a few seconds.")
                        .font(.system(size: 12, weight: .regular, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 26)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
        }
        .onAppear {
            withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { spin = true }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(action.progressTitle). Remote functions may take a few seconds.")
    }
}

// MARK: - Trip recording banner
//
// The detector already knows a trip is under way; nothing showed it. This is the
// status surface for that, not a new tracker. No speed or distance is invented:
// only what is genuinely recorded (start time) is displayed.

struct TripRecordingBanner: View {
    @ObservedObject private var detector = AutoTripDetector.shared

    var body: some View {
        Group {
            if detector.isRunning, let trip = detector.current {
                card(startedAt: trip.startedAt)
            }
        }
    }

    private func card(startedAt: Date) -> some View {
        CardSurface(padding: 14) {
            HStack(spacing: 12) {
                Circle()
                    .fill(Theme.danger)
                    .frame(width: 9, height: 9)
                    .overlay(
                        Circle().stroke(Theme.danger.opacity(0.35), lineWidth: 5)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("Trip recording")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text("\(elapsed(since: startedAt, now: context.date)) · detected automatically")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                Spacer()

                Button {
                    Haptic.tap()
                    detector.stop()
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.danger)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.surfaceSunken))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop recording this trip")
            }
        }
    }

    private func elapsed(since start: Date, now: Date) -> String {
        let total = max(0, Int(now.timeIntervalSince(start)))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%02d:%02d", m, s)
    }
}
