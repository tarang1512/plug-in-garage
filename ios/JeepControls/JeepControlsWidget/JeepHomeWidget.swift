import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Tesla-style widget palette

private enum WTheme {
    static let bg = Color(red: 0.04, green: 0.04, blue: 0.05)
    static let surface = Color(red: 0.11, green: 0.11, blue: 0.12)
    static let textPrimary = Color.white
    static let textSecondary = Color(white: 0.60)
    static let textTertiary = Color(white: 0.40)
    static let accent = Color(red: 0.25, green: 0.72, blue: 0.98)
    static let success = Color(red: 0.20, green: 0.85, blue: 0.55)
    static let warning = Color(red: 1.00, green: 0.62, blue: 0.16)
    static let danger = Color(red: 0.98, green: 0.28, blue: 0.30)
}

struct JeepHomeWidget: Widget {
    let kind: String = "JeepHomeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: JeepProvider()) { entry in
            JeepHomeWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    ZStack {
                        WTheme.bg
                        RadialGradient(
                            colors: [WTheme.accent.opacity(0.16), .clear],
                            center: .top,
                            startRadius: 0,
                            endRadius: 220
                        )
                    }
                }
        }
        .configurationDisplayName("Jeep Controls")
        .description("Lock, unlock, or start your Jeep.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct JeepEntry: TimelineEntry {
    let date: Date
    let isLocked: Bool?
    let engineRunning: Bool?
    let lastUpdate: String
    let odometer: String
    let range: String
    let battery: String
    let coolant: String
    let address: String
}

struct JeepProvider: TimelineProvider {
    func placeholder(in context: Context) -> JeepEntry {
        JeepEntry(date: Date(), isLocked: true, engineRunning: false,
                  lastUpdate: "just now",
                  odometer: "21,901 mi", range: "390 mi",
                  battery: "--", coolant: "--",
                  address: "Sample location")
    }

    func getSnapshot(in context: Context, completion: @escaping (JeepEntry) -> Void) {
        let entry = JeepProvider.cachedEntry() ?? (context.isPreview ? placeholder(in: context) : Self.emptyEntry())
        completion(entry)
        Task.detached { await JeepProvider.refreshCache() }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<JeepEntry>) -> Void) {
        let entry = JeepProvider.cachedEntry() ?? (context.isPreview ? placeholder(in: context) : Self.emptyEntry())
        let next = Calendar.current.date(byAdding: .minute, value: 2, to: Date()) ?? Date().addingTimeInterval(120)
        completion(Timeline(entries: [entry], policy: .after(next)))
        Task.detached { await JeepProvider.refreshCache() }
    }

    private static func emptyEntry() -> JeepEntry {
        JeepEntry(date: Date(), isLocked: nil, engineRunning: nil, lastUpdate: "—",
                  odometer: "—", range: "—", battery: "—", coolant: "—", address: "—")
    }

    // MARK: - Cache (widget providers must return synchronously)

    private static let cacheKey = "jeep.widget.entry"

    /// Shared container so the app and widget extension see the same cache.
    nonisolated(unsafe) static let sharedDefaults: UserDefaults = {
        UserDefaults(suiteName: "group.ai.patelbot.jeepcontrols") ?? .standard
    }()

    static func cachedEntry() -> JeepEntry? {
        guard let dict = sharedDefaults.dictionary(forKey: cacheKey) else { return nil }
        guard let date = dict["date"] as? Date else { return nil }
        // Ignore stale cache older than 30 minutes
        if Date().timeIntervalSince(date) > 1800 { return nil }
        return JeepEntry(
            date: date,
            isLocked: dict["isLocked"] as? Bool,
            engineRunning: dict["engineRunning"] as? Bool,
            lastUpdate: dict["lastUpdate"] as? String ?? "--",
            odometer: dict["odometer"] as? String ?? "--",
            range: dict["range"] as? String ?? "--",
            battery: dict["battery"] as? String ?? "--",
            coolant: dict["coolant"] as? String ?? "--",
            address: "--"
        )
    }

    static func storeEntry(_ e: JeepEntry) {
        var payload: [String: Any] = [
            "date": e.date,
            "lastUpdate": e.lastUpdate,
            "odometer": e.odometer,
            "range": e.range,
            "battery": e.battery,
            "coolant": e.coolant,
            "address": "--"
        ]
        if let locked = e.isLocked { payload["isLocked"] = locked }
        if let running = e.engineRunning { payload["engineRunning"] = running }
        guard PropertyListSerialization.propertyList(payload, isValidFor: .binary) else { return }
        sharedDefaults.set(payload, forKey: cacheKey)
    }

    /// Called by the app after it reverse-geocodes, so the widget never needs to.
    static func storeAddress(_ address: String) {
        sharedDefaults.removeObject(forKey: "jeep.widget.address")
    }

    static func refreshCache() async {
        // The public build has no backend, and the widget cannot read the app's
        // Keychain session, so it must never fetch on its own — the app pushes
        // the snapshot through the shared App Group container.
        if LoginGate.required { return }
        let entry = await fetchEntry()
        storeEntry(entry)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Pulls live vehicle stats from the local backend.
    static func fetchEntry() async -> JeepEntry {
        let now = Date()
        do {
            let dash = try await JeepAPI.shared.dashboard(force: true)

            func fmt(_ v: Double?, _ suffix: String, decimals: Int = 0) -> String {
                guard let v = v else { return "--" }
                return String(format: "%.\(decimals)f%@", v, suffix)
            }

            let odo: String
            if let mi = dash.odometer.miles, mi > 0 {
                let f = NumberFormatter()
                f.numberStyle = .decimal
                f.maximumFractionDigits = 0
                odo = (f.string(from: NSNumber(value: mi)) ?? "\(Int(mi))") + " mi"
            } else {
                odo = "--"
            }

            let batt = dash.battery.soc.map { String(format: "%.0f%%", $0) } ?? "--"
            let coolant = dash.temps.coolant.map { String(format: "%.0f\u{00B0}", $0) } ?? "--"
            let addr = sharedDefaults.string(forKey: "jeep.widget.address") ?? "--"

            return JeepEntry(
                date: now,
                isLocked: dash.isLocked,
                engineRunning: dash.engineRunning,
                lastUpdate: DateFormatter.localizedString(from: now, dateStyle: .none, timeStyle: .short),
                odometer: odo,
                range: fmt(dash.range.totalMiles, " mi"),
                battery: batt,
                coolant: coolant,
                address: addr
            )
        } catch {
            return JeepEntry(
                date: now,
                isLocked: nil,
                engineRunning: nil,
                lastUpdate: "offline",
                odometer: "--", range: "--", battery: "--", coolant: "--",
                address: sharedDefaults.string(forKey: "jeep.widget.address") ?? "--"
            )
        }
    }
}

struct JeepHomeWidgetView: View {
    var entry: JeepEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .systemSmall:  smallView
        case .systemLarge:  largeView
        default:            mediumView
        }
    }

    // MARK: Small — hero car + lock state

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("4xe")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(WTheme.textPrimary)
                Spacer()
                Circle()
                    .fill(entry.isLocked == true ? WTheme.success : WTheme.warning)
                    .frame(width: 7, height: 7)
            }

            Image("JeepSide")
                .resizable()
                .scaledToFit()
                .padding(.vertical, 3)
                .shadow(color: .black.opacity(0.5), radius: 6, y: 4)

            HStack(spacing: 3) {
                Image(systemName: "location.fill")
                    .font(.system(size: 7, weight: .semibold))
                    .foregroundStyle(WTheme.accent)
                Text(entry.address)
                    .privacySensitive()
                    .font(.system(size: 8, weight: .medium, design: .rounded))
                    .foregroundStyle(WTheme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.bottom, 5)

            HStack(spacing: 6) {
                WidgetActionChip(icon: "lock.fill", tint: WTheme.accent, action: .lock)
                WidgetActionChip(icon: "lock.open.fill", tint: WTheme.warning, action: .unlock)
                WidgetActionChip(icon: "fanblades.fill", tint: WTheme.success, action: .start)
            }
        }
    }

    // MARK: Medium — car + full control row

    private var mediumView: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("GRAND CHEROKEE")
                        .font(.system(size: 8, weight: .semibold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(WTheme.textTertiary)
                    Text("4xe")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(WTheme.textPrimary)
                }
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: entry.isLocked == true ? "lock.fill" : "lock.open.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(entry.isLocked == true ? WTheme.success : WTheme.warning)
                    Text(entry.isLocked == true ? "Locked" : (entry.isLocked == false ? "Unlocked" : "--"))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(WTheme.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(WTheme.surface))
            }

            HStack(spacing: 10) {
                Image("JeepSide")
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 48)
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 5)

                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.address)
                    .privacySensitive()
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(WTheme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(entry.range)
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(WTheme.accent)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                WidgetActionTile(label: "Lock", icon: "lock.fill", tint: WTheme.accent, action: .lock)
                WidgetActionTile(label: "Unlock", icon: "lock.open.fill", tint: WTheme.warning, action: .unlock)
                WidgetActionTile(label: "Start", icon: "fanblades.fill", tint: WTheme.success, action: .start)
                WidgetActionTile(label: "Stop", icon: "fanblades.slash.fill", tint: WTheme.danger, action: .stop)
            }
        }
    }

    // MARK: Large — dashboard

    private var largeView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("GRAND CHEROKEE")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(WTheme.textTertiary)
                    Text("4xe")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(WTheme.textPrimary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 5) {
                        Circle().fill(WTheme.success).frame(width: 6, height: 6)
                        Text("Connected")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(WTheme.textSecondary)
                    }
                    Text(entry.lastUpdate)
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(WTheme.textTertiary)
                }
            }

            Image("JeepSide")
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 66)
                .frame(maxWidth: .infinity)
                .shadow(color: .black.opacity(0.55), radius: 12, y: 8)

            HStack(spacing: 5) {
                Image(systemName: "location.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(WTheme.accent)
                Text(entry.address)
                    .privacySensitive()
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(WTheme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                StatPill(icon: "gauge.with.dots.needle.67percent", title: "ODOMETER",
                         value: entry.odometer, tint: WTheme.accent)
                StatPill(icon: "fuelpump.fill", title: "RANGE",
                         value: entry.range, tint: WTheme.success)
                StatPill(icon: "battery.75percent", title: "BATTERY",
                         value: entry.battery, tint: WTheme.warning)
            }

            HStack(spacing: 8) {
                StatPill(icon: entry.isLocked == true ? "lock.fill" : "lock.open.fill",
                         title: "DOORS",
                         value: entry.isLocked == true ? "Locked" : (entry.isLocked == false ? "Unlocked" : "--"),
                         tint: entry.isLocked == true ? WTheme.success : WTheme.warning)
                StatPill(icon: "fanblades.fill", title: "ENGINE",
                         value: entry.engineRunning == true ? "Running" : (entry.engineRunning == false ? "Off" : "--"),
                         tint: entry.engineRunning == true ? WTheme.success : WTheme.textTertiary)
                StatPill(icon: "thermometer.medium", title: "COOLANT",
                         value: entry.coolant, tint: WTheme.accent)
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                WidgetActionTile(label: "Lock", icon: "lock.fill", tint: WTheme.accent, action: .lock)
                WidgetActionTile(label: "Unlock", icon: "lock.open.fill", tint: WTheme.warning, action: .unlock)
                WidgetActionTile(label: "Start", icon: "fanblades.fill", tint: WTheme.success, action: .start)
                WidgetActionTile(label: "Stop", icon: "fanblades.slash.fill", tint: WTheme.danger, action: .stop)
            }
        }
    }
}

// MARK: - Widget components

struct WidgetActionTile: View {
    let label: String
    let icon: String
    let tint: Color
    let action: JeepAction

    var body: some View {
        Button(intent: JeepControlIntent(action: action)) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                Text(label)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.34), tint.opacity(0.15)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(tint.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct WidgetActionChip: View {
    let icon: String
    let tint: Color
    let action: JeepAction

    var body: some View {
        Button(intent: JeepControlIntent(action: action)) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(0.30))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(tint.opacity(0.45), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

struct StatPill: View {
    let icon: String
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 8, weight: .medium, design: .rounded))
                    .foregroundStyle(WTheme.textTertiary)
                Text(value)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(WTheme.textPrimary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(WTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
        )
    }
}
