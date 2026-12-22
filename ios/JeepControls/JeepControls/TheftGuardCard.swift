import SwiftUI

/// Theft-alarm notifications. The vehicle's own security state, which the app
/// showed nothing about before.
struct TheftGuardCard: View {
    @State private var status: TheftStatus?
    @State private var enabled = true
    @State private var suppression: TheftSuppression?
    @State private var busy = false
    @State private var message: String?
    @State private var failed = false

    var body: some View {
        CardSurface(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Theft Guard")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    statePill
                }

                Toggle(isOn: $enabled) {
                    Text("Alarm notifications")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                }
                .tint(Theme.success)
                .onChange(of: enabled) { _, _ in
                    // load() can echo the server state back into `enabled` once
                    // busy has cleared; that would re-enter apply() and bounce
                    // the toggle visually. Drop re-fires while busy.
                    guard !busy else { return }
                    Task { await apply() }
                }

                if enabled {
                    HStack {
                        Text("Quiet for")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                        Spacer()
                        Menu {
                            Button("Never") { suppression = nil; Task { await apply() } }
                            ForEach(TheftSuppression.allCases) { s in
                                Button(s.label) { suppression = s; Task { await apply() } }
                            }
                        } label: {
                            Text(suppression?.label ?? "Never")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }

                if let message {
                    Text(message)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(failed ? Theme.danger : Theme.textTertiary)
                } else if status?.isSuppressed == true, let d = status?.suppressionDuration, !d.isEmpty {
                    Text("Notifications suppressed (\(d.lowercased())).")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.warning)
                }
            }
            .opacity(busy ? 0.6 : 1)
        }
        .task { await load() }
    }

    private var statePill: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(status?.isSuppressed == true ? Theme.warning : Theme.success)
                .frame(width: 6, height: 6)
            Text(status?.isSuppressed == true ? "suppressed" : "active")
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
        }
    }

    private func load() async {
        do {
            let s = try await JeepAPI.shared.theftStatus()
            withAnimation(Theme.smooth) {
                status = s
                enabled = !(s?.isSuppressed ?? false)
            }
        } catch {
            message = "Security state unavailable."
        }
    }

    private func apply() async {
        busy = true
        failed = false
        do {
            _ = try await JeepAPI.shared.setTheftNotifications(
                enabled: enabled, suppression: enabled ? suppression : nil)
            message = enabled ? "Notifications enabled." : "Notifications disabled."
            try? await Task.sleep(nanoseconds: 400_000_000)
            await load()
        } catch {
            failed = true
            message = "Vehicle rejected the change."
        }
        busy = false
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !failed { message = nil }
        }
    }
}
