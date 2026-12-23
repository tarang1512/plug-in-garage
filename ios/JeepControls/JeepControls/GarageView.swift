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
                DocumentVaultCard()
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

            Text(detector.isEnabled
                 ? (detector.current != nil ? "Recording a drive now · \(detector.lastSignal)" : "Watching for a drive · \(detector.lastSignal)")
                 : "Off. Turn on to log drives the car's own history misses.")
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

// MARK: - Document vault

private struct DocumentVaultCard: View {
    @ObservedObject private var store = DocumentVaultStore.shared
    @State private var showingScanner = false
    @State private var pendingKind = "Insurance"
    @State private var showingKindPicker = false
    @State private var preview: VaultDocument?

    private let kinds = ["Licence", "Insurance", "Title", "Other"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Documents")
                    .font(Theme.Text.title)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button {
                    Haptic.tap()
                    showingKindPicker = true
                } label: {
                    Label("Scan", systemImage: "doc.viewfinder")
                        .font(Theme.Text.label)
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }

            Text("Encrypted on this phone. Nothing here is uploaded.")
                .font(Theme.Text.micro)
                .foregroundStyle(Theme.textTertiary)

            if store.documents.isEmpty {
                Text("No documents stored.")
                    .font(Theme.Text.body)
                    .foregroundStyle(Theme.textTertiary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(store.documents) { doc in
                            Button { preview = doc } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Group {
                                        if let image = store.image(for: doc) {
                                            Image(uiImage: image)
                                                .resizable()
                                                .scaledToFill()
                                        } else {
                                            Image(systemName: "lock.doc")
                                                .font(.system(size: 24))
                                                .foregroundStyle(Theme.textTertiary)
                                        }
                                    }
                                    .frame(width: 96, height: 124)
                                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusTile, style: .continuous))

                                    Text(doc.kind)
                                        .font(Theme.Text.micro)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Delete", role: .destructive) { store.delete(doc) }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .confirmationDialog("What is this document?", isPresented: $showingKindPicker) {
            ForEach(kinds, id: \.self) { kind in
                Button(kind) {
                    pendingKind = kind
                    showingScanner = true
                }
            }
        }
        .sheet(isPresented: $showingScanner) {
            DocumentScanner { image in
                try? store.add(image: image, title: pendingKind, kind: pendingKind)
            }
            .ignoresSafeArea()
        }
        .sheet(item: $preview) { doc in
            VaultPreview(document: doc)
        }
    }
}

private struct VaultPreview: View {
    let document: VaultDocument
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = DocumentVaultStore.shared

    var body: some View {
        NavigationStack {
            Group {
                if let image = store.image(for: document) {
                    ScrollView([.horizontal, .vertical]) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .padding()
                    }
                } else {
                    ContentUnavailableView("Cannot open",
                                           systemImage: "lock.trianglebadge.exclamationmark",
                                           description: Text("The key for this document is not available on this device."))
                }
            }
            .background(Theme.background)
            .navigationTitle(document.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
