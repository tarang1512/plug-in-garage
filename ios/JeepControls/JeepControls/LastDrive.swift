import SwiftUI

// MARK: - Last drive
//
// The cloud keeps a full telemetry record of the most recent trip: 4.01 mi in
// 9m25s, top 69 mph, 62% electric, idle time, hard-event counts, start and end
// addresses. None of it was visible anywhere in the app.
//
// Deliberately plain about units: the US account reports miles and mph, so those
// are shown. Efficiency fields exist but their unit isn't documented, so they are
// left out rather than guessed.

struct LastDrive: Sendable {
    let distanceMiles: Double
    let durationSeconds: Double
    let topSpeedMph: Double
    let averageSpeedMph: Double
    let electricPercent: Double
    let idleSeconds: Double
    let hardBraking: Int
    let hardAcceleration: Int
    let hardCornering: Int
    let startedAt: Date?
    let from: String?
    let to: String?

    var hasHardEvents: Bool { hardBraking + hardAcceleration + hardCornering > 0 }
}

enum LastDriveDecoding {
    static func from(_ data: Data) throws -> LastDrive? {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        guard let payload = root["Data"] as? [String: Any] else { return nil }

        func num(_ key: String) -> Double? {
            if let d = payload[key] as? Double { return d }
            if let i = payload[key] as? Int { return Double(i) }
            if let s = payload[key] as? String { return Double(s) }
            return nil
        }
        func address(_ key: String) -> String? {
            guard let loc = payload[key] as? [String: Any],
                  let addr = loc["address"] as? [String: Any] else { return nil }
            let free = addr["freeformAddress"] as? String
            let street = addr["streetName"] as? String
            let municipal = addr["municipality"] as? String
            return free ?? [street, municipal].compactMap { $0 }.joined(separator: ", ")
        }

        guard let distance = num("distance"), distance > 0 else { return nil }
        let start = num("startTime").map { Date(timeIntervalSince1970: $0 / 1000) }

        return LastDrive(
            distanceMiles: distance,
            durationSeconds: (num("duration") ?? 0) / 1000,
            topSpeedMph: num("topSpeed") ?? 0,
            averageSpeedMph: num("averageSpeed") ?? 0,
            electricPercent: num("evModePercentage") ?? 0,
            idleSeconds: (num("idleTime") ?? 0) / 1000,
            hardBraking: Int(num("numHardBraking") ?? 0),
            hardAcceleration: Int(num("numHardAcceleration") ?? 0),
            hardCornering: Int(num("numHardCornering") ?? 0),
            startedAt: start,
            from: address("startLocation"),
            to: address("endLocation"))
    }
}

struct LastDriveCard: View {
    let drive: LastDrive?

    var body: some View {
        CardSurface(padding: 18) {
            if let d = drive {
                content(d)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    eyebrow
                    Text("No completed drives reported yet.")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    private var eyebrow: some View {
        Text("Last drive")
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .tracking(0.6).textCase(.uppercase)
            .foregroundStyle(Theme.textTertiary)
    }

    @ViewBuilder
    private func content(_ d: LastDrive) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                eyebrow
                Spacer()
                Text(when(d.startedAt))
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
            }

            // Two hero numbers, the only things that matter at a glance.
            HStack(alignment: .firstTextBaseline, spacing: 22) {
                metric(value: String(format: "%.1f", d.distanceMiles), unit: "mi")
                metric(value: "\(minutes(d.durationSeconds))", unit: "min")
                Spacer(minLength: 0)
            }

            if d.from != nil || d.to != nil {
                route(d)
            }

            HStack(spacing: 8) {
                chip(symbol: "speedometer", text: "Avg \(Int(d.averageSpeedMph.rounded())) mph")
                chip(symbol: "gauge.with.dots.needle.67percent", text: "Top \(Int(d.topSpeedMph.rounded())) mph")
                chip(symbol: "bolt.fill", text: "\(Int(d.electricPercent.rounded()))% electric")
            }

            if d.hasHardEvents || d.idleSeconds > 60 {
                Divider().overlay(Theme.hairline)
                HStack(spacing: 14) {
                    if d.idleSeconds > 60 {
                        smallStat("\(Int((d.idleSeconds / 60).rounded())) min", "idling")
                    }
                    if d.hardBraking > 0 { smallStat("\(d.hardBraking)", "hard braking") }
                    if d.hardAcceleration > 0 { smallStat("\(d.hardAcceleration)", "hard accel") }
                    if d.hardCornering > 0 { smallStat("\(d.hardCornering)", "hard cornering") }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func metric(value: String, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
            Text(unit)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
        }
    }

    private func route(_ d: LastDrive) -> some View {
        HStack(alignment: .top, spacing: 9) {
            VStack(spacing: 3) {
                Circle().fill(Theme.accent).frame(width: 6, height: 6)
                Rectangle().fill(Theme.hairline).frame(width: 1, height: 14)
                Circle().fill(Theme.textTertiary).frame(width: 6, height: 6)
            }
            .padding(.top, 4)
            VStack(alignment: .leading, spacing: 7) {
                Text(short(d.from))
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                Text(short(d.to))
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
        }
    }

    private func chip(symbol: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold))
            Text(text).font(.system(size: 10, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(Theme.textSecondary)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.surfaceSunken))
    }

    private func smallStat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Text(label)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
        }
    }

    private func minutes(_ seconds: Double) -> Int {
        max(1, Int((seconds / 60).rounded()))
    }

    private func short(_ address: String?) -> String {
        guard let address, !address.isEmpty else { return "—" }
        // Keep the street and town, drop the country and postcode noise.
        let parts = address.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count >= 2 { return parts.prefix(2).joined(separator: ", ") }
        return address
    }

    private func when(_ date: Date?) -> String {
        guard let date else { return "" }
        let cal = Calendar.current
        let day: String
        if cal.isDateInToday(date) {
            day = "Today"
        } else if cal.isDateInYesterday(date) {
            day = "Yesterday"
        } else {
            day = date.formatted(.dateTime.month(.abbreviated).day())
        }
        return "\(day) · \(date.formatted(.dateTime.hour().minute()))"
    }
}

struct LastDriveSection: View {
    @State private var drive: LastDrive?
    @State private var loaded = false

    var body: some View {
        LastDriveCard(drive: drive)
            .task {
                guard !loaded else { return }
                loaded = true
                drive = await VehicleReports.lastDrive()
            }
    }
}
