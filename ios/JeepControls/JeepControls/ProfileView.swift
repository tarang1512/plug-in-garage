import SwiftUI

/// Vehicle + account details, the things a normal car app keeps on a profile
/// screen: what the vehicle is, which account is signed in, and the way out.
struct ProfileView: View {
    @Binding var dash: JeepDashboard?
    @State private var details: VehicleDetails?
    @State private var loading = false
    @State private var signedOut = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                vehicleCard
                accountCard
                aboutCard
                signOutCard
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 96)
            .padding(.top, 4)
        }
    }

    // MARK: - Vehicle

    private var vehicleCard: some View {
        CardSurface(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                sectionTitle("Vehicle")

                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "car.side.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Theme.surfaceRaised))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(details?.displayName ?? "My Vehicle")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        if let sub = details?.subtitle {
                            Text(sub)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(Theme.textTertiary)
                        } else {
                            Text("Vehicle")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                    Spacer()
                    if loading { ProgressView().tint(Theme.textTertiary) }
                }

                VStack(spacing: 0) {
                    if let vin = details?.vin ?? dash?.vin { row("VIN", vin, mono: true) }
                    if let plate = details?.licensePlate { row("Plate", plate) }
                    if let color = details?.color { row("Colour", color) }
                    if let odo = dash?.odometer.miles {
                        row("Odometer", String(format: "%.0f mi", odo))
                    }
                    if let soc = dash?.battery.soc {
                        row("Battery", String(format: "%.0f%%", soc))
                    }
                    if let fuel = dash?.fuel.percent {
                        row("Fuel", String(format: "%.0f%%", fuel))
                    }
                    if let ts = dash?.timestamp {
                        let age = Date().timeIntervalSince1970 - ts / 1000
                        row("Last update", ageText(age))
                    }
                }
                .padding(.top, 2)
            }
        }
        .task { await loadDetails() }
    }

    private var accountCard: some View {
        CardSurface(padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("Account")
                HStack(spacing: 12) {
                    Image(systemName: DemoMode.isActive ? "sparkles" : "person.crop.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(DemoMode.isActive ? Theme.warning : Theme.success)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(DemoMode.isActive ? "Sample data" : "Signed in")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Text(DemoMode.isActive
                             ? "Preview mode — no vehicle account used"
                             : (JeepAuth.storedSession() != nil
                                ? "Uconnect account on this device"
                                : "No saved session"))
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    Spacer()
                }
                if !DemoMode.isActive, let s = JeepAuth.storedSession() {
                    Divider().overlay(Theme.hairline)
                    row("Signed in until", sessionExpiryText(s))
                    Text("The vehicle access token renews automatically each hour; you stay signed in.")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var aboutCard: some View {
        CardSurface(padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("About")
                linkRow("Privacy Policy", "hand.raised.fill",
                        URL(string: "https://tarang15121996.github.io/4xe-companion-site/privacy.html"))
                linkRow("Support", "questionmark.circle.fill",
                        URL(string: "https://tarang15121996.github.io/4xe-companion-site/support.html"))
                Divider().overlay(Theme.hairline)
                row("Version", appVersion)
            }
        }
    }

    private var signOutCard: some View {
        Button {
            signedOut = true
            DemoMode.isActive = false
            // FIXED: Graceful sign-out instead of exit(0).
            // exit(0) kills the process immediately, which can:
            // 1. Corrupt Keychain writes in flight
            // 2. Leave UIKit in an inconsistent state
            // 3. Skip app lifecycle callbacks
            // Use a Task with proper cleanup, then transition to login screen.
            Task {
                await JeepAuth.shared.signOut()
                // Notify the app to return to login gate instead of killing process
                await MainActor.run {
                    NotificationCenter.default.post(name: .init("JeepSignOutComplete"), object: nil)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                Text(DemoMode.isActive ? "Exit preview" : "Sign out and delete data")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Theme.danger)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: Theme.radiusButton, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusButton, style: .continuous)
                    .strokeBorder(Theme.danger.opacity(0.35), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .padding(.bottom, 8)
    }

    // MARK: - Pieces

    private func sectionTitle(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .tracking(0.8).textCase(.uppercase)
            .foregroundStyle(Theme.textTertiary)
    }

    private func row(_ label: String, _ value: String, mono: Bool = false) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 11, weight: .semibold,
                              design: mono ? .monospaced : .rounded))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func linkRow(_ title: String, _ icon: String, _ url: URL?) -> some View {
        if let url {
            Link(destination: url) {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 18)
                    Text(title)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "v\(v) (\(b))"
    }

    private func ageText(_ s: Double) -> String {
        if s < 60 { return "just now" }
        if s < 3600 { return String(format: "%.0fm ago", s / 60) }
        if s < 86400 { return String(format: "%.0fh ago", s / 3600) }
        return String(format: "%.0fd ago", s / 86400)
    }

    /// How long the stored sign-in lasts, not the hourly token.
    private func sessionExpiryText(_ s: JeepSession) -> String {
        if let life = s.sessionLifetime, life > 0 {
            if life >= 172_800 {
                let days = Int((life / 86_400).rounded())
                return "\(days) days"
            }
            return expiryText(s.savedAt.addingTimeInterval(life))
        }
        return "until you sign out"
    }

    private func expiryText(_ d: Date) -> String {
        let left = d.timeIntervalSinceNow
        if left <= 0 { return "expired" }
        if left < 3600 { return String(format: "in %.0f min", left / 60) }
        return String(format: "in %.1f h", left / 3600)
    }

    private func loadDetails() async {
        loading = true
        defer { loading = false }
        details = await VehicleDetails.load()
    }
}

// MARK: - Model

struct VehicleDetails: Codable, Sendable {
    var vin: String?
    var nickname: String?
    var modelYear: String?
    var model: String?
    var color: String?
    var licensePlate: String?

    var displayName: String {
        if let n = nickname, !n.isEmpty { return n }
        let parts = [modelYear, model].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? "Grand Cherokee 4xe" : parts.joined(separator: " ")
    }

    var subtitle: String? {
        let name = displayName
        let parts = [modelYear, model].compactMap { $0 }.filter { !$0.isEmpty }
        let joined = parts.joined(separator: " ")
        return joined.isEmpty || joined == name ? nil : joined
    }

    /// Reads the first present value among several candidate key spellings and
    /// leaves the field out entirely when the vehicle does not report it.
    static func pick(_ json: [String: Any], _ keys: [String]) -> String? {
        for k in keys {
            if let v = json[k] as? String, !v.isEmpty { return v }
            if let v = json[k] as? Int { return String(v) }
            if let v = json[k] as? Double { return String(format: "%.0f", v) }
        }
        // Case-insensitive second pass.
        let lower = Dictionary(uniqueKeysWithValues: json.map { ($0.key.lowercased(), $0.value) })
        for k in keys {
            if let v = lower[k.lowercased()] as? String, !v.isEmpty { return v }
            if let v = lower[k.lowercased()] as? Int { return String(v) }
        }
        return nil
    }

    /// Unwraps the details payload into a flat dictionary, tolerating the
    /// several shapes the endpoint has been seen to return.
    static func flatten(_ data: Data) -> [String: Any]? {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return nil }
        if let dict = json as? [String: Any] {
            if let inner = dict["vehicleDetails"] as? [String: Any] { return inner }
            if let inner = dict["details"] as? [String: Any] { return inner }
            return dict
        }
        if let list = json as? [[String: Any]] { return list.first }
        return nil
    }

    static func load() async -> VehicleDetails? {
        if DemoMode.isActive {
            return VehicleDetails(vin: "DEMO0000000000000", nickname: "My Vehicle",
                                  modelYear: "2023", model: "Plug-in Hybrid",
                                  color: "Graphite", licensePlate: "DEMO 1")
        }
        guard LoginGate.required, let session = JeepAuth.storedSession() else {
            return nil
        }
        do {
            let vins = try await JeepCloud.shared.vehicles(session)
            guard let vin = vins.first else { return nil }
            if let data = try? await JeepCloud.shared.vehicleDetails(session, vin: vin),
               let raw = Self.flatten(data) {
                var d = VehicleDetails(
                    vin: pick(raw, ["vin"]),
                    nickname: pick(raw, ["nickname", "nickName", "vehicleNickname"]),
                    modelYear: pick(raw, ["year", "modelYear"]),
                    model: pick(raw, ["modelDescription", "model", "modelName"]),
                    color: pick(raw, ["color", "colorName", "exteriorColor"]),
                    licensePlate: pick(raw, ["licensePlate", "plate", "licensePlateNumber"]))
                if d.vin == nil { d.vin = vin }
                return d
            }
            return VehicleDetails(vin: vin)
        } catch {
            await JeepAPILogger.shared.log("details error: \(error.localizedDescription)")
            return nil
        }
    }
}
