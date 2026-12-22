import SwiftUI

/// The vehicle's own message feed. The official app shows this; ours showed
/// nothing, even though the payload was already reachable.
///
/// Read-only, so a failure degrades to a quiet line instead of touching the
/// control path.

struct VehicleNotification: Identifiable {
    let id: String
    let title: String
    let body: String?
    let date: Date?
}

struct VehicleNotificationsCard: View {
    @State private var items: [VehicleNotification] = []
    @State private var loading = false
    @State private var unavailable = false

    var body: some View {
        CardSurface(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Vehicle messages")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    if !items.isEmpty {
                        Text("\(items.count)")
                            .font(Theme.Text.micro)
                            .foregroundStyle(Theme.textTertiary)
                    }
                }

                if loading && items.isEmpty {
                    Text("Checking messages…")
                        .font(Theme.Text.micro)
                        .foregroundStyle(Theme.textTertiary)
                } else if items.isEmpty {
                    Text(unavailable ? "Messages aren't available for this vehicle." : "No messages.")
                        .font(Theme.Text.micro)
                        .foregroundStyle(Theme.textTertiary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(items.prefix(5).enumerated()), id: \.element.id) { index, item in
                            if index > 0 { Divider().overlay(Theme.hairline) }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(2)
                                if let body = item.body, !body.isEmpty {
                                    Text(body)
                                        .font(Theme.Text.micro)
                                        .foregroundStyle(Theme.textSecondary)
                                        .lineLimit(3)
                                }
                                if let date = item.date {
                                    Text(NotificationDateFormat.medium(date))
                                        .font(Theme.Text.micro)
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 9)
                        }
                    }
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        if DemoMode.isActive { return }
        guard LoginGate.required, let session = JeepAuth.storedSession() else { return }
        do {
            let vins = try await JeepCloud.shared.vehicles(session)
            guard let vin = vins.first else { return }
            let dict = try await VehicleReports.fetch(
                "/v1/accounts/\(session.uid)/vehicles/\(vin)/notifications/", session)
            let rows = VehicleNotificationsCard.rows(in: dict)
            await JeepAPILogger.shared.log("notifications rows: \(rows.count) keys: \(dict.keys.sorted())")
            items = rows.enumerated().compactMap { index, row in
                let title = (row["title"] as? String)
                    ?? (row["subject"] as? String)
                    ?? (row["notificationType"] as? String)
                    ?? (row["commandName"] as? String)
                guard let title, !title.isEmpty else { return nil }
                let body = (row["body"] as? String)
                    ?? (row["message"] as? String)
                    ?? (row["description"] as? String)
                var date: Date?
                for key in ["date", "createdDate", "timestamp", "notificationDate"] {
                    if let epoch = row[key] as? Double { date = Date(timeIntervalSince1970: epoch / 1000); break }
                    if let raw = row[key] as? String {
                        if let epoch = Double(raw) { date = Date(timeIntervalSince1970: epoch / 1000); break }
                        if let parsed = NotificationDateFormat.parse(raw) { date = parsed; break }
                    }
                }
                return VehicleNotification(id: "\(index)-\(title)", title: title, body: body, date: date)
            }
        } catch {
            await JeepAPILogger.shared.log("notifications error: \(error.localizedDescription)")
            unavailable = true
        }
    }

    /// Payload shape varies by model year, so look for the first array of
    /// objects rather than betting on one key.
    static func rows(in dict: [String: Any], depth: Int = 0) -> [[String: Any]] {
        guard depth < 4 else { return [] }
        for key in ["notifications", "messages", "items", "data", "notificationList"] {
            if let rows = dict[key] as? [[String: Any]] { return rows }
        }
        for key in dict.keys.sorted() {
            if let nested = dict[key] as? [String: Any] {
                let found = rows(in: nested, depth: depth + 1)
                if !found.isEmpty { return found }
            }
        }
        return []
    }
}

/// Date parsing for the feeds. Both helpers are main-actor bound because
/// DateFormatter is not Sendable and these are only ever used from views.
@MainActor
enum NotificationDateFormat {
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private static let dayOnly: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    private static let mediumFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()

    static func parse(_ raw: String) -> Date? {
        isoFractional.date(from: raw) ?? isoPlain.date(from: raw) ?? dayOnly.date(from: raw)
    }

    static func medium(_ date: Date) -> String { mediumFormatter.string(from: date) }
}
