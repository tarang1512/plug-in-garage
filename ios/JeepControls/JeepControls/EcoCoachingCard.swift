import SwiftUI

/// Eco-coaching: the vehicle's own driving scores, which the app had no way to
/// show before. Backed by /eco/last-trip, /eco/best-trip and /eco/profiles.
struct EcoCoachingCard: View {
    @State private var profiles: [String] = []
    @State private var profile: String?
    @State private var last: EcoTrip?
    @State private var best: EcoTrip?
    @State private var loading = false
    @State private var failure: String?

    var body: some View {
        CardSurface(padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                header

                if let failure {
                    Text(failure)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if loading && last == nil {
                    HStack(spacing: 8) {
                        ProgressView().tint(Theme.accent).scaleEffect(0.8)
                        Text("Loading eco scores…")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else if let last {
                    lastTrip(last)
                    if let best, let bestScore = best.ecoIndex, bestScore > (last.ecoIndex ?? 0) {
                        Divider().overlay(Theme.hairline)
                        bestTrip(best)
                    }
                } else {
                    Text("No scored trips yet. Drive a little and the vehicle will start scoring.")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .task { await load() }
    }

    private var header: some View {
        HStack {
            Text("Eco Coaching")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .tracking(0.6).textCase(.uppercase)
                .foregroundStyle(Theme.textTertiary)
            Spacer()
            if profiles.count > 1 {
                Menu {
                    Button("All drivers") { profile = nil; Task { await load() } }
                    ForEach(profiles, id: \.self) { p in
                        Button(p) { profile = p; Task { await load() } }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(profile ?? "All drivers")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .foregroundStyle(Theme.accent)
                }
            }
        }
    }

    // MARK: - Rows

    private func lastTrip(_ t: EcoTrip) -> some View {
        HStack(alignment: .top, spacing: 16) {
            scoreRing(t.ecoIndex ?? 0, caption: "last trip")

            VStack(alignment: .leading, spacing: 9) {
                subScores(t.breakdown)
                if let miles = t.distanceMiles, let mins = t.minutes {
                    Text(String(format: "%.1f mi · %.0f min", miles, mins))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
                if let ev = t.drivenElectricOnlyPercentage {
                    Text(String(format: "%.0f%% electric only", ev))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.success)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func bestTrip(_ t: EcoTrip) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.warning)
            VStack(alignment: .leading, spacing: 2) {
                Text("Best trip")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                if let d = t.started {
                    Text(d.formatted(date: .abbreviated, time: .omitted))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            Spacer()
            if let miles = t.distanceMiles {
                Text(String(format: "%.0f mi", miles))
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
            }
            Text(String(format: "%.0f", t.ecoIndex ?? 0))
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.warning)
        }
    }

    private func scoreRing(_ score: Double, caption: String) -> some View {
        let clamped = max(0, min(100, score))
        return ZStack {
            Circle().stroke(Theme.surfaceSunken, lineWidth: 9)
            Circle()
                .trim(from: 0, to: clamped / 100)
                .stroke(
                    AngularGradient(colors: [Theme.success, Theme.accent, Theme.success], center: .center),
                    style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(String(format: "%.0f", clamped))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text(caption)
                    .font(.system(size: 7, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(width: 78, height: 78)
    }

    private func subScores(_ items: [(String, Double)]) -> some View {
        HStack(spacing: 10) {
            ForEach(items, id: \.0) { name, value in
                VStack(alignment: .leading, spacing: 4) {
                    Text(name)
                        .font(.system(size: 8, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                    Text(String(format: "%.0f", value))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(color(for: value))
                }
            }
        }
    }

    private func color(for score: Double) -> Color {
        if score >= 80 { return Theme.success }
        if score >= 60 { return Theme.warning }
        return Theme.danger
    }

    // MARK: - Loading

    private func load() async {
        loading = true
        failure = nil
        do {
            if profiles.isEmpty {
                profiles = (try? await JeepAPI.shared.ecoProfiles()) ?? []
            }
            async let lastTrip = JeepAPI.shared.ecoLastTrip(profile: profile)
            async let bestTrip = JeepAPI.shared.ecoBestTrip(profile: profile)
            let (l, b) = try await (lastTrip, bestTrip)
            withAnimation(Theme.smooth) {
                last = l
                best = b
            }
        } catch {
            failure = "Eco data unavailable right now."
        }
        loading = false
    }
}
