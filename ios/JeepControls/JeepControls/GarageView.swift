import SwiftUI
import UIKit
import VisionKit

/// The "Garage" tab: the three owner-side tools that sit beside the live vehicle data.
///
/// The message feed reads the vehicle's own notifications; the rest are
/// phone-local tools. Only reads are used here, so nothing on this tab can
/// change the vehicle's state.
struct GarageView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                TheftGuardCard()
                VehicleNotificationsCard()
                AutoTripsCard()
                ExpenseLogView()
                    .modelContainer(for: ServiceExpense.self)
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - Auto trips

private struct AutoTripsCard: View {
    @ObservedObject private var detector = AutoTripDetector.shared
    @ObservedObject private var store = AutoTripStore.shared
    @State private var showingAll = false

    private var driveStatusText: String {
        guard detector.isEnabled else { return "Off. Turn on to log drives the car's own history misses." }
        let action = detector.current != nil ? "Recording a drive now" : "Watching for a drive"
        return "\(action) · \(detector.lastSignal)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Auto trips")
                    .font(Theme.Text.title)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { detector.isEnabled },
                    set: { detector.isEnabled = $0 }
                ))
                .labelsHidden()
                .tint(Theme.accent)
            }

            Text(driveStatusText)
                .font(Theme.Text.micro)
                .foregroundStyle(detector.isEnabled ? Theme.textSecondary : Theme.textTertiary)

            if store.trips.isEmpty {
                Text("No drives detected yet.")
                    .font(Theme.Text.body)
                    .foregroundStyle(Theme.textTertiary)
            } else {
                VStack(spacing: 0) {
                    ForEach(store.trips.prefix(showingAll ? store.trips.count : 3)) { trip in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(trip.startedAt, format: .dateTime.weekday(.abbreviated).hour().minute())
                                    .font(Theme.Text.body)
                                    .foregroundStyle(Theme.textPrimary)
                                Text(trip.startSignals.joined(separator: " · "))
                                    .font(Theme.Text.micro)
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            Spacer()
                            Text("\(trip.durationMinutes) min")
                                .font(Theme.Text.value)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(.vertical, 8)
                        if trip.id != store.trips.prefix(showingAll ? store.trips.count : 3).last?.id {
                            Divider().overlay(Theme.hairline)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 2)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))

                if store.trips.count > 3 {
                    Button(showingAll ? "Show less" : "Show all \(store.trips.count)") {
                        withAnimation(Theme.smooth) { showingAll.toggle() }
                    }
                    .font(Theme.Text.label)
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
