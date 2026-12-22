import Foundation
import SwiftUI
import SwiftData

// MARK: - Model

/// A repair, service or running cost the owner paid for.
///
/// Local only. It exists so the owner can answer "what has this car cost me this
/// year" without a spreadsheet, and it pairs with the existing service history
/// (which says what was done, not what it cost).
@Model
final class ServiceExpense {
    var id: UUID = UUID()
    var date: Date = Date()
    var category: String = "Service"
    var amount: Double = 0
    var odometerKm: Double?
    var note: String = ""

    init(date: Date = Date(),
         category: String = "Service",
         amount: Double,
         odometerKm: Double? = nil,
         note: String = "") {
        self.id = UUID()
        self.date = date
        self.category = category
        self.amount = amount
        self.odometerKm = odometerKm
        self.note = note
    }

    static let categories = ["Service", "Tyres", "Repair", "Insurance", "Charging", "Fuel", "Other"]
}

// MARK: - View

struct ExpenseLogView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ServiceExpense.date, order: .reverse) private var expenses: [ServiceExpense]

    @State private var showingAdd = false
    @State private var pendingDelete: ServiceExpense?

    private var thisYear: Double {
        let year = Calendar.current.component(.year, from: Date())
        return expenses
            .filter { Calendar.current.component(.year, from: $0.date) == year }
            .reduce(0) { $0 + $1.amount }
    }

    private var allTime: Double {
        expenses.reduce(0) { $0 + $1.amount }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Costs")
                    .font(Theme.Text.title)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button {
                    Haptic.tap()
                    showingAdd = true
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(Theme.Text.label)
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                metric("This year", thisYear)
                metric("All time", allTime)
            }

            if expenses.isEmpty {
                Text("No costs logged yet. Add a service or a set of tyres and the totals fill in.")
                    .font(Theme.Text.body)
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(expenses) { expense in
                        row(expense)
                        if expense.id != expenses.last?.id {
                            Divider().overlay(Theme.hairline)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
            }
        }
        .sheet(isPresented: $showingAdd) {
            AddExpenseSheet()
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog("Delete this cost?",
                            isPresented: Binding(get: { pendingDelete != nil },
                                                 set: { if !$0 { pendingDelete = nil } })) {
            Button("Delete", role: .destructive) {
                if let expense = pendingDelete {
                    context.delete(expense)
                    try? context.save()
                }
                pendingDelete = nil
            }
        }
    }

    private func metric(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased())
                .font(Theme.Text.micro)
                .foregroundStyle(Theme.textTertiary)
            Text(value, format: .currency(code: Locale.current.currency?.identifier ?? "USD"))
                .font(Theme.Text.value)
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.radiusTile, style: .continuous))
    }

    private func row(_ expense: ServiceExpense) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.category)
                    .font(Theme.Text.body)
                    .foregroundStyle(Theme.textPrimary)
                Text(expense.date, format: .dateTime.day().month(.abbreviated).year())
                    .font(Theme.Text.micro)
                    .foregroundStyle(Theme.textTertiary)
                if !expense.note.isEmpty {
                    Text(expense.note)
                        .font(Theme.Text.micro)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Text(expense.amount, format: .currency(code: Locale.current.currency?.identifier ?? "USD"))
                .font(Theme.Text.label)
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onLongPressGesture { pendingDelete = expense }
    }
}

private struct AddExpenseSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var date = Date()
    @State private var category = ServiceExpense.categories[0]
    @State private var amountText = ""
    @State private var odometerText = ""
    @State private var note = ""

    private var amount: Double? {
        Double(amountText.replacingOccurrences(of: ",", with: "."))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    Picker("Category", selection: $category) {
                        ForEach(ServiceExpense.categories, id: \.self) { Text($0) }
                    }
                    TextField("Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                    TextField("Odometer (km, optional)", text: $odometerText)
                        .keyboardType(.numberPad)
                    TextField("Note", text: $note)
                }
            }
            .navigationTitle("Add cost")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let amount else { return }
                        let expense = ServiceExpense(
                            date: date,
                            category: category,
                            amount: amount,
                            odometerKm: Double(odometerText),
                            note: note.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        context.insert(expense)
                        try? context.save()
                        dismiss()
                    }
                    .disabled(amount == nil)
                }
            }
        }
    }
}
