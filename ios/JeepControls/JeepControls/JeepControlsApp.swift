import SwiftUI
import MapKit
import WidgetKit

@main
struct JeepControlsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            AuthGate { ContentView() }
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
                // Locks the interface to portrait at runtime as well as in Info.plist,
                // so a fold or a rotated handset cannot land on the landscape layout
                // that was never designed. iPad keeps its own orientations.
                .onAppear {
                    if UIDevice.current.userInterfaceIdiom == .phone {
                        AppDelegate.orientationLock = .portrait
                    }
                }
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case vehicle, energy, plan, history, garage, profile
    var id: String { rawValue }
    var title: String {
        switch self {
        case .vehicle: return "Vehicle"
        case .energy: return "Energy"
        case .plan: return "Stats"
        case .history: return "History"
        case .garage: return "Garage"
        case .profile: return "Profile"
        }
    }
    var icon: String {
        switch self {
        case .vehicle: return "car.side.fill"
        case .energy: return "bolt.fill"
        case .plan: return "chart.bar.fill"
        case .history: return "chart.xyaxis.line"
        case .garage: return "shippingbox.fill"
        case .profile: return "person.crop.circle.fill"
        }
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var dash: JeepDashboard?
    @State private var errorText: String?
    @State private var isLoading = false
    @State private var showLogs = false
    @State private var logs = ""
    @State private var tab: AppTab = .vehicle
    @State private var appeared = false
    @State private var carOffset: CGFloat = 0
    @State private var glow = false
    @State private var flash: FlashKind?
    @State private var showMap = false
    @State private var confirmPanic = false
    /// Panic needs two separate confirmations: it is loud, public and cannot be
    /// taken back once the horn starts.
    @State private var confirmPanicFinal = false
    /// Command failures are surfaced in the banner only; they must not make the
    /// vehicle look offline when its data is current.
    @State private var commandError: String?
    @State private var showPinPrompt = false
    /// Non-nil while a vehicle command is in flight — drives the progress overlay.
    @State private var busyAction: JeepAction?
    /// Lock state from a confirmed command, used when the vehicle reports none.
    @State private var localLock: Bool? = LastKnownLock.current?.locked
    /// When that command was confirmed, for the provenance line.
    @State private var localLockAt: Date? = LastKnownLock.current?.at
    /// True while asking the car itself for a fresh report.
    @State private var checkingCar = false
    @State private var pinAction: JeepAction?
    @State private var address: String = ""
    /// Last range reading persisted to the App Group. Shown as a fallback when
    /// the live dashboard fetch fails (vehicle unreachable, signed out, etc).
    @State private var cachedRangeMiles: Double?
    @State private var cachedRangeAt: Date?

    enum FlashKind { case success, failure }

    var body: some View {
        ZStack {
            Theme.appBackground

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 18)
                    .padding(.top, 46)
                    .padding(.bottom, 10)

                TabView(selection: $tab) {
                    vehicleTab.tag(AppTab.vehicle)
                    EnergyTabView(dash: dash).tag(AppTab.energy)
                    PlanTabView(dash: dash).tag(AppTab.plan)
                    HistoryTabView(dash: dash).tag(AppTab.history)
                    GarageView().tag(AppTab.garage)
                    ProfileView(dash: $dash).tag(AppTab.profile)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                tabBar
            }

            // In-app outcome banner (mirrors the iOS notification).
            if let banner {
                VStack {
                    BannerView(text: banner.text, isSuccess: banner.isSuccess)
                        .padding(.top, 6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    Spacer()
                }
                .allowsHitTesting(false)
            }
        }
        .overlay {
            if let action = busyAction {
                CommandProgressOverlay(action: action)
            }
        }
        .animation(Theme.smooth, value: banner)
        .animation(Theme.springSnappy, value: busyAction)
        .confirmationDialog(
            DemoMode.isActive ? "Leave sample data?" : "Delete my data?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button(DemoMode.isActive ? "Exit preview" : "Delete and sign out", role: .destructive) {
                DemoMode.isActive = false
                // await: signOut is actor-isolated, and exit(0) must not race the
                // keychain wipe or the token survives the "delete" path.
                Task {
                    await JeepAuth.shared.signOut()
                    // FIXED: Graceful sign-out via notification instead of exit(0)
                    // exit(0) kills the process immediately, corrupting state
                    await MainActor.run {
                        NotificationCenter.default.post(name: .init("JeepSignOutComplete"), object: nil)
                    }
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This removes the saved access token from this device. There is no server copy.")
        }
        .confirmationDialog(
            pendingAction.map { "\($0.title)?" } ?? "Confirm",
            isPresented: Binding(
                get: { pendingAction != nil },
                set: { if !$0 { pendingAction = nil } }),
            titleVisibility: .visible
        ) {
            Button("Yes, \(pendingAction?.title ?? "do it")") {
                guard let action = pendingAction else { return }
                pendingAction = nil
                Task { await run(action) }
            }
            Button("Cancel", role: .cancel) { pendingAction = nil }
        } message: {
            Text("This will send a command to the vehicle.")
        }
        .preferredColorScheme(.dark)
        .task { await keepSessionFresh() }
        // iOS suspends the 45-minute loop while the app is backgrounded, so a
        // phone left overnight comes back with hour-old Cognito credentials.
        // Renew on foreground instead of waiting for the next tick.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await renewIfStale() }
        }
        .task {
            await refresh()
            withAnimation(Theme.springBouncy.delay(0.05)) { appeared = true }
            // Decorative drift and glow. Both stop under Reduce Motion.
            if !UIAccessibility.isReduceMotionEnabled {
                withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) { carOffset = 6 }
                withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) { glow = true }
            } else {
                glow = true
            }
        }
        .overlay(alignment: .top) {
            if let flash {
                Rectangle()
                    .fill(flash == .success ? Theme.success : Theme.danger)
                    .frame(height: 3)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .ignoresSafeArea()
            }
        }
        .sheet(isPresented: $showLogs) { LogSheet(logs: logs, isPresented: $showLogs) }
        .confirmationDialog(
            "Sound panic alarm?",
            isPresented: $confirmPanic,
            titleVisibility: .visible
        ) {
            Button("Continue", role: .destructive) {
                confirmPanicFinal = true
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Step 1 of 2. This will flash the lights and sound the horn.")
        }
        .confirmationDialog(
            "Confirm panic — are you sure?",
            isPresented: $confirmPanicFinal,
            titleVisibility: .visible
        ) {
            Button("Yes, sound the alarm", role: .destructive) {
                Task { await run(.panic) }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Step 2 of 2. The horn will sound immediately and can be heard outside the vehicle.")
        }
        .sheet(isPresented: $showPinPrompt) {
            PinEntrySheet(isPresented: $showPinPrompt) { pin, remember in
                if remember { PinStore.save(pin) }
                let pending = pinAction
                pinAction = nil
                if let pending { Task { await run(pending) } }
            }
        }
        .sheet(isPresented: $showMap) {
            if let loc = dash?.location, let lat = loc.lat, let lon = loc.lon {
                MapSheet(
                    lat: lat,
                    lon: lon,
                    freshness: loc.freshnessText,
                    isStale: loc.stale == true,
                    isApprox: loc.approximate == true
                )
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Plug-in Garage")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .tracking(1.5).textCase(.uppercase)
                    .foregroundStyle(Theme.textTertiary)
                Text("My Vehicle")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text(appVersion)
                    .font(.system(size: 8, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer()

            if LoginGate.required {
                Button {
                    confirmDelete = true
                } label: {
                    Image(systemName: DemoMode.isActive ? "sparkles" : "person.crop.circle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DemoMode.isActive ? Theme.warning : Theme.textSecondary)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Theme.surface))
                }
                .buttonStyle(.plain)
                .padding(.trailing, 6)
            }

            if let dash = dash, let ts = dash.timestamp {
                let age = Date().timeIntervalSince1970 - ts / 1000
                let ageText = freshnessLabel(ageSeconds: age)
                let isStale = age > 300
                HStack(spacing: 3) {
                    Circle().fill(isStale ? Theme.warning : Theme.success).frame(width: 5, height: 5)
                    Text(ageText)
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(isStale ? Theme.warning : Theme.success)
                }
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(Capsule().fill(Theme.surface))
            }

            HStack(spacing: 5) {
                PulseDot(color: connectionColor)
                Text(connectionLabel)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(Capsule().fill(Theme.surface))
            .overlay(Capsule().strokeBorder(Theme.hairlineStrong, lineWidth: 1))

            if dash == nil, let cached = cachedRangeLabel {
                Text(cached)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(Capsule().fill(Theme.surface))
                    .overlay(Capsule().strokeBorder(Theme.hairlineStrong, lineWidth: 1))
            }

            Button {
                Task {
                    logs = await JeepAPILogger.shared.allLines()
                    showLogs = true
                }
            } label: {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(8)
                    .background(Circle().fill(Theme.surface))
            }
            .buttonStyle(.plain)
        }
    }

    private var connectionLabel: String {
        if dash != nil { return errorText == nil ? "Live" : "Limited" }
        return errorText == nil ? "Syncing" : "Offline"
    }

    /// Range fallback shown in the header when the live fetch fails. Avoids
    /// the range card flashing "—" every time the API hiccups.
    private var cachedRangeLabel: String? {
        guard let miles = cachedRangeMiles else { return nil }
        let ago = cachedRangeAt.map { freshnessLabel(ageSeconds: Date().timeIntervalSince($0)) } ?? ""
        let suffix = ago.isEmpty ? "" : " · \(ago)"
        return String(format: "%.0f mi last known%@", miles, suffix)
    }
    private var connectionColor: Color {
        if dash != nil { return errorText == nil ? Theme.success : Theme.warning }
        return errorText == nil ? Theme.textTertiary : Theme.danger
    }

    /// Build/version string read straight from the bundle, e.g. "v1.0 (1)".
    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let mode = BuildFlavor.label.isEmpty ? "" : " · \(BuildFlavor.label)"
        return "v\(v) (\(b))\(mode)"
    }

    // MARK: - Tab bar

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { t in
                Button {
                    Haptic.tap()
                    withAnimation(Theme.springSnappy) { tab = t }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon)
                            .font(.system(size: 15, weight: .semibold))
                            .symbolEffect(.bounce, value: tab == t)
                        Text(t.title)
                            .font(Theme.Text.micro)
                    }
                    .foregroundStyle(tab == t ? Theme.accent : Theme.textTertiary)
                    .frame(maxWidth: .infinity)
                    // 44pt floor: the tab is the primary navigation control and must
                    // stay hittable even though its glyph is small.
                    .frame(minHeight: 44)
                    .padding(.vertical, 4)
                    .background {
                        if tab == t {
                            RoundedRectangle(cornerRadius: Theme.radiusTile, style: .continuous)
                                .fill(Theme.accent.opacity(0.12))
                                .padding(.horizontal, 6)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(tab == t ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [.clear, Theme.background.opacity(0.85)],
                startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    /// Bottom spacing every scroll view needs so its last card clears the tab bar.
    private var tabBarClearance: CGFloat { 96 }

    // MARK: - Vehicle tab

    private var vehicleTab: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                TripRecordingBanner()
                heroImage
                if let gas = dash?.insights?.gasTrip, gas.flagged == true {
                    InlineAlert(icon: "fuelpump.fill", text: gas.message ?? "",
                                tint: Theme.warning)
                }
                statusCard
                FuelBarCard(percent: dash?.fuel.percent,
                            rangeText: dash?.rangeText)
                // Tyre pressure lives on the Plan (service) tab, not here.
                metricsGrid
                controlsGrid
                checkCarButton
                refreshButton
            }
            .padding(.horizontal, 18)
            .padding(.bottom, tabBarClearance)
        }
    }

    private var heroImage: some View {
        ZStack {
            Ellipse()
                .fill(RadialGradient(
                    colors: [Theme.accent.opacity(glow ? 0.26 : 0.10), .clear],
                    center: .center, startRadius: 4, endRadius: 190))
                .frame(height: 108).blur(radius: 22).offset(y: 12)

            Image("JeepSide")
                .resizable().scaledToFit()
                .offset(x: carOffset)
                .shadow(color: .black.opacity(0.55), radius: 16, y: 10)
                .scaleEffect(appeared ? 1 : 0.94)
                .opacity(appeared ? 1 : 0)
        }
        .frame(height: 140)
    }

    private var statusCard: some View {
        CardSurface(padding: 14) {
            VStack(spacing: 11) {
                HStack(spacing: 8) {
                    // Unknown must not look "Unlocked": show a neutral icon and
                    // the word Unknown rather than implying a state.
                    statusPill(
                        icon: resolvedLock == nil
                            ? "questionmark.circle"
                            : (resolvedLock == true ? "lock.fill" : "lock.open.fill"),
                        text: resolvedLock == nil
                            ? "Lock —"
                            : (resolvedLock == true ? "Locked" : "Unlocked"),
                        tint: resolvedLock == nil
                            ? Theme.textTertiary
                            : (resolvedLock == true ? Theme.success : Theme.warning))
                    statusPill(
                        icon: "fanblades.fill",
                        text: dash?.engineRunning == true ? "Running" : "Off",
                        tint: dash?.engineRunning == true ? Theme.success : Theme.textTertiary)
                    statusPill(
                        icon: "bolt.car.fill",
                        text: dash?.evText ?? "—",
                        tint: Theme.accent)
                }
                // How old is this reading? The pills alone made a stale car
                // look live, which is the one thing a remote-control app must
                // never imply.
                VehicleFreshnessLine(timestamp: dash?.timestamp,
                                     cached: dash?.range.cachedAt != nil)
                if dash?.isLocked == nil, localLockAt == nil {
                    // Verified on this VIN: v1/v2/v3 status carry no lock key,
                    // remote/status returns {}, and DEEPREFRESH is refused
                    // (403/400). Saying so beats a dash that looks like loading.
                    Text("This vehicle doesn't report lock state")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
                if dash?.isLocked == nil, let at = localLockAt {
                    // Say where the lock state came from: the car itself did not
                    // report it, so this is the last command the cloud confirmed.
                    Text("Lock state from your command \(LastKnownLock.ageText(at)) · may differ if you used your key")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    /// Vehicle-reported state when available, else the last confirmed command.
    /// Never a guess: nil means unknown and renders as "Lock —".
    private var resolvedLock: Bool? {
        dash?.isLocked ?? localLock
    }

    private func statusPill(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: Theme.radiusTile, style: .continuous)
            .fill(Theme.surfaceSunken))
    }

    /// Tyre pressures straight from the vehicle (kPa converted to PSI in the
    /// cloud layer). Shown only when the car actually reports them.
    private var tyreCard: some View {
        Group {
            if let t = dash?.tires, (t.fl != nil || t.fr != nil || t.rl != nil || t.rr != nil) {
                CardSurface(padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Tyre pressure")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .tracking(0.6).textCase(.uppercase)
                            .foregroundStyle(Theme.textTertiary)
                        HStack(spacing: 10) {
                            tyreWheel("FL", t.fl)
                            tyreWheel("FR", t.fr)
                            tyreWheel("RL", t.rl)
                            tyreWheel("RR", t.rr)
                        }
                    }
                }
            }
        }
    }

    private func tyreWheel(_ label: String, _ psi: Double?) -> some View {
        // Under 32 PSI reads as low for a Grand Cherokee 4xe; the vehicle's own
        // warning flag is not exposed by this endpoint, so this is a plain
        // threshold on the reported pressure, not a claim from the car.
        let low = (psi ?? 99) < 32
        return VStack(spacing: 3) {
            Text(label)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
            Text(psi.map { String(format: "%.0f", $0) } ?? "--")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(psi == nil ? Theme.textTertiary : (low ? Theme.warning : Theme.textPrimary))
            Text("psi")
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceRaised)
        )
    }

    private var metricsGrid: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                MetricTile(icon: "gauge.with.dots.needle.67percent", title: "Odometer",
                           value: dash?.odometerText ?? "--", tint: Theme.accent)
                MetricTile(icon: "fuelpump.fill",
                           title: dash?.range.cachedAt != nil ? "Range (last known)" : "Range",
                           value: dash?.rangeText ?? "--",
                           tint: dash?.range.cachedAt != nil ? Theme.textTertiary : Theme.success)
                MetricTile(icon: "drop.fill", title: "Fuel",
                           value: dash?.fuelText ?? "--", tint: Theme.warning)
            }
            HStack(spacing: 8) {
                MetricTile(icon: "bolt.car.fill", title: "Battery",
                           value: dash?.evText ?? "--", tint: Theme.accent)
                MetricTile(icon: "thermometer.medium", title: "Coolant",
                           value: dash?.temps.coolant.map { String(format: "%.0f°", $0) } ?? "--",
                           tint: Theme.warning)
                MetricTile(icon: "bolt.fill", title: "Charging",
                           value: dash?.chargingText ?? "--", tint: Theme.textSecondary)
            }
            if let lat = dash?.location.lat, let lon = dash?.location.lon {
                MiniMapCard(
                    lat: lat,
                    lon: lon,
                    address: address.isEmpty ? "Loading address…" : address,
                    onTap: { showMap = true },
                    freshness: dash?.location.freshnessText,
                    isStale: dash?.location.stale == true
                )
            }
        }
    }

    private var controlsGrid: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ActionTile(title: "Lock", icon: "lock.fill", tint: Theme.accent,
                           isActive: dash?.isLocked == true, compact: true,
                           isEnabled: supports(.lock)) { request(.lock) }
                ActionTile(title: "Unlock", icon: "lock.open.fill", tint: Theme.warning,
                           isActive: dash?.isLocked == false, compact: true,
                           isEnabled: supports(.unlock)) { request(.unlock) }
                ActionTile(title: "Start", icon: "fanblades.fill", tint: Theme.success,
                           isActive: dash?.engineRunning == true, compact: true,
                           isEnabled: supports(.start)) { request(.start) }
                ActionTile(title: "Stop", icon: "fanblades.slash.fill", tint: Theme.danger,
                           isActive: dash?.engineRunning == false, compact: true,
                           isEnabled: supports(.stop)) { request(.stop) }
            }
            ActionTile(title: "Panic", icon: "exclamationmark.triangle.fill", tint: Theme.danger,
                       isActive: false, compact: true,
                       isEnabled: supports(.panic)) {
                Haptic.tap()
                confirmPanic = true
            }
        }
    }

    /// Fob changes are invisible to the cloud, so the only way to learn the real
    /// lock state is to ask the vehicle to report. One tap, one wake.
    private var checkCarButton: some View {
        Button {
            Task { await checkCarNow() }
        } label: {
            HStack(spacing: 8) {
                if checkingCar {
                    ProgressView().tint(Theme.textSecondary).scaleEffect(0.8)
                } else {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                Text(checkingCar ? "Asking the car…" : "Check car now")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: Theme.radiusTile, style: .continuous)
                .fill(Theme.surfaceSunken))
        }
        .buttonStyle(.plain)
        .disabled(checkingCar)
        .accessibilityHint("Asks the vehicle to upload a fresh status, including door lock state")
    }

    private func checkCarNow() async {
        guard !checkingCar else { return }
        withAnimation(Theme.springSnappy) { checkingCar = true }
        defer { Task { withAnimation(Theme.smooth) { checkingCar = false } } }
        guard let session = JeepAuth.storedSession(),
              let pin = PinStore.load(), !pin.isEmpty else { return }
        do {
            let vins = try await JeepCloud.shared.vehicles(session)
            guard let vin = vins.first else { return }
            let token = try await JeepCloud.shared.pinAuth(session, pin: pin)
            let ok = await JeepCloud.shared.deepRefresh(session, vin: vin, pinAuth: token)
            await JeepAPILogger.shared.log("check car: \(ok ? "reported" : "no report")")
            if !ok {
                // Both attempts were refused for this vehicle. Say it instead of
                // leaving the user to wonder whether the tap registered.
                withAnimation(Theme.springSnappy) {
                    commandError = "This vehicle doesn't allow a remote status refresh."
                }
                try? await Task.sleep(nanoseconds: 3_500_000_000)
                withAnimation(Theme.smooth) { commandError = nil }
            }
        } catch {
            await JeepAPILogger.shared.log("check car error: \(error.localizedDescription)")
        }
        await refresh()
    }

    private var refreshButton: some View {
        Button {
            Task { await refresh() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .rotationEffect(.degrees(isLoading ? 360 : 0))
                    .animation(isLoading
                               ? .linear(duration: 0.9).repeatForever(autoreverses: false)
                               : .default, value: isLoading)
                Text("Refresh").font(Theme.Text.label)
            }
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity)
            // 44pt floor so the refresh control meets the tap target minimum.
            .frame(minHeight: 44)
            .padding(.vertical, 4)
            .background(Capsule().fill(Theme.surface))
            .overlay(Capsule().strokeBorder(Theme.hairlineStrong, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Energy tab

    // MARK: - Plan tab

    // MARK: - History tab

    // MARK: - Derived / actions

    private var locationText: String {
        guard let lat = dash?.location.lat, let lon = dash?.location.lon else { return "No location" }
        return String(format: "%.3f, %.3f", lat, lon)
    }

    /// Commands this VIN actually supports; nil until loaded.
    @State private var caps: JeepCapabilities?
    /// Transient in-app banner describing the last command outcome.
    @State private var banner: CommandBanner?
    /// Action waiting on the user's confirmation (safe-mode builds only).
    @State private var pendingAction: JeepAction?
    /// Timestamp of the last command, used to debounce double taps.
    @State private var lastCommandAt: Date = .distantPast
    /// Public builds: sign-out / data deletion confirmation (App Store 5.1.1(v)).
    @State private var confirmDelete = false

    /// Cognito hands out credentials that last about an hour. Renew them well
    /// before they lapse using the stored identity token, so a long-running app
    /// never drops into the signed-out state or shows empty cards. No password
    /// and no re-login are involved: this re-mints the same session.
    /// FIXED: Added proper cancellation check with timeout to prevent runaway tasks.
    private func keepSessionFresh() async {
        while !Task.isCancelled {
            do {
                try await Task.sleep(nanoseconds: 45 * 60 * 1_000_000_000)
            } catch {
                // Task was cancelled during sleep - exit cleanly
                return
            }
            guard LoginGate.required, let stale = JeepAuth.storedAnySession() else { continue }
            if let renewed = await JeepAuth.shared.refreshIfPossible(stale) {
                await JeepAPILogger.shared.log("session kept fresh (expires \(renewed.credentials.expiration))")
            } else {
                await JeepAPILogger.shared.log("session renewal failed — sign-in required")
            }
        }
    }

    /// Re-mint Cognito credentials when returning to the app with stale ones.
    /// This is a renewal from the stored sign-in, not a new login: no password.
    private func renewIfStale() async {
        guard LoginGate.required, JeepAuth.storedSession() == nil,
              let stale = JeepAuth.storedAnySession() else { return }
        if let renewed = await JeepAuth.shared.refreshIfPossible(stale) {
            await JeepAPILogger.shared.log(
                "session renewed on foreground (expires \(renewed.credentials.expiration))")
        } else {
            await JeepAPILogger.shared.log("session renewal failed — sign-in required")
        }
    }

    private func refresh() async {
        isLoading = true
        await JeepAPILogger.shared.clear()
        // Cognito credentials last about an hour. Renew them from the stored
        // identity token before loading, otherwise the app silently falls back
        // to the signed-out state mid-session.
        if LoginGate.required, JeepAuth.storedSession() == nil,
           let stale = JeepAuth.storedAnySession() {
            if let renewed = await JeepAuth.shared.refreshIfPossible(stale) {
                await JeepAPILogger.shared.log("session renewed (expires \(renewed.credentials.expiration))")
            } else {
                await JeepAPILogger.shared.log("session renewal failed — sign-in required")
            }
        }
        if let stored = JeepAuth.storedSession(), let days = stored.sessionLifetime {
            await JeepAPILogger.shared.probe(String(format: "SESSION_LIFETIME %.1f days", days / 86_400))
        }
        do {
            // First, trigger backend to poll Jeep API for fresh data
            try? await JeepAPI.shared.forceBackendRefresh()
            // Then fetch the updated dashboard
            let d = try await JeepAPI.shared.dashboard(force: true)
            withAnimation(Theme.springSnappy) {
                dash = d
                errorText = nil
            }
            // Persist the most recent range reading into the App Group so the
            // widget (and a later failed refresh) can still show a number.
            JeepWidgetSnapshot.storeRangeMiles(d.range.totalMiles)
            // Publish the fresh snapshot to the App Group so the widget mirrors
            // the app immediately (same suite + entry key the widget provider reads).
            var resolved: String?
            if let lat = d.location.lat, let lon = d.location.lon {
                resolved = await AddressResolver.short(lat: lat, lon: lon)
            }
            if let resolved = resolved {
                withAnimation(Theme.smooth) { address = resolved }
                JeepWidgetSnapshot.storeAddress(resolved)
            }
            let payload = JeepWidgetSnapshot.payload(from: d, address: resolved, date: Date())
            JeepWidgetSnapshot.store(payload)
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            withAnimation(Theme.springSnappy) { errorText = error.localizedDescription }
            logs = await JeepAPILogger.shared.allLines()
            if let cached = JeepWidgetSnapshot.loadRangeMiles() {
                cachedRangeMiles = cached.miles
                cachedRangeAt = cached.fetchedAt
            }
        }
        // Load (or refresh) which commands this VIN actually supports, so the
        // controls grid never offers a button the car cannot honour.
        if caps == nil { await loadCapabilities() }
        await JeepNotifier.requestAuthorizationIfNeeded()
        isLoading = false
    }

    /// Outcome banner shown inside the app as well as the iOS notification.
    struct CommandBanner: Identifiable, Equatable {
        let id = UUID()
        let text: String
        let isSuccess: Bool
    }

    /// Safe-mode builds ask before doing anything; normal builds run at once.
    private func request(_ action: JeepAction) {
        if BuildFlavor.requiresConfirmation {
            pendingAction = action
        } else {
            Task { await run(action) }
        }
    }

    private func showBanner(_ text: String, success: Bool) {
        withAnimation(Theme.springSnappy) {
            banner = CommandBanner(text: text, isSuccess: success)
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if banner?.text == text {
                withAnimation(Theme.smooth) { banner = nil }
            }
        }
    }

    /// Compact "live / stale 5m / stale 3h" label for the header.
    private func freshnessLabel(ageSeconds: Double) -> String {
        if ageSeconds > 3600 { return "stale " + String(format: "%.0fh", ageSeconds / 3600) }
        if ageSeconds > 60 { return "stale " + String(format: "%.0fm", ageSeconds / 60) }
        return "live"
    }

    /// Whether this vehicle can perform the action. Unknown -> allow.
    private func supports(_ action: JeepAction) -> Bool {
        caps?.supports(action) ?? true
    }

    /// Load the vehicle's command capabilities (cached server-side for an hour).
    private func loadCapabilities() async {
        do { caps = try await JeepAPI.shared.capabilities() } catch { await JeepAPILogger.shared.log("capabilities error: \(error)") }
    }

    private func run(_ action: JeepAction) async {
        // Debounce: ignore a repeat press within 2.5s. Prevents a double tap
        // from firing two vehicle commands.
        guard Date().timeIntervalSince(lastCommandAt) > 2.5 else { return }
        lastCommandAt = Date()

        isLoading = true
        await JeepAPILogger.shared.clear()
        // Public builds require Face ID / passcode before every vehicle
        // command. Personal builds skip it. The PIN the cloud still asks for
        // is a separate factor, handled inside JeepAPI.send.
        let authorized = await BiometricGate.authorize(reason: "\(action.title) your vehicle")
        if !authorized {
            Haptic.tap()
            isLoading = false
            return
        }
        withAnimation(Theme.springSnappy) { busyAction = action }
        do {
            let result = try await JeepAPI.shared.send(action: action)

            // Tell the user what the car actually did: in-app banner + iOS notification.
            JeepNotifier.commandResult(action: action, result: result)
            let ok = !result.isUnsupported && result.state != "failed"
            // A confirmed lock/unlock is a fact about the car right now, and the
            // vehicle does not report lock state on this endpoint. Reflect it
            // immediately with the right symbol rather than waiting for a field
            // that will never arrive.
            if ok, action == .lock || action == .unlock {
                let locked = (action == .lock)
                withAnimation(Theme.springSnappy) {
                    localLock = locked
                    localLockAt = Date()
                }
                LastKnownLock.record(locked: locked)
            }
            showBanner("\(action.title): \(result.outcomeText)", success: ok)

            // The backend now reports what the vehicle actually did.
            if result.isUnsupported {
                Haptic.error()
                withAnimation(Theme.springSnappy) {
                    commandError = result.outcomeText
                    flash = .failure
                }
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                withAnimation(Theme.smooth) { flash = nil }
            } else if result.state == "failed" {
                Haptic.error()
                withAnimation(Theme.springSnappy) {
                    commandError = result.outcomeText
                    flash = .failure
                }
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                withAnimation(Theme.smooth) { flash = nil }
            } else {
                Haptic.success()
                withAnimation(Theme.springBouncy) { flash = .success }
                if !result.isConfirmed {
                    // Sent but unconfirmed — say so instead of implying success.
                    await JeepAPILogger.shared.log("unconfirmed: \(result.outcomeText)")
                }
                try? await Task.sleep(nanoseconds: 450_000_000)
                withAnimation(Theme.smooth) { flash = nil }
                try? await Task.sleep(nanoseconds: 900_000_000)
                await refresh()
            }
        } catch {
            Haptic.error()
            withAnimation(Theme.smooth) { busyAction = nil }
            if error.localizedDescription.localizedCaseInsensitiveContains("pin") {
                pinAction = action
                showPinPrompt = true
                isLoading = false
                return
            }
            withAnimation(Theme.springSnappy) {
                commandError = error.localizedDescription
                flash = .failure
            }
            try? await Task.sleep(nanoseconds: 900_000_000)
            withAnimation(Theme.smooth) { flash = nil }
        }
        withAnimation(Theme.smooth) { busyAction = nil }
        isLoading = false
    }
}

struct LoadingPlaceholder: View {
    @State private var spin = false
    var body: some View {
        VStack(spacing: 10) {
            ProgressView().tint(Theme.accent)
            Text("Loading vehicle data…")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.top, 60)
    }
}

// MARK: - Orientation lock

/// SwiftUI has no direct orientation lock, so the app delegate carries it.
final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationLock: UIInterfaceOrientationMask = .portrait

    /// Install the notification delegate early so foreground banners work.
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        JeepNotifier.configure()
        return true
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .pad
            ? .all
            : AppDelegate.orientationLock
    }
}


/// Small top-of-screen banner for command outcomes.
struct BannerView: View {
    let text: String
    let isSuccess: Bool

    private var tint: Color { isSuccess ? Theme.success : Theme.danger }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(tint.opacity(0.45), lineWidth: 1))
        )
        .padding(.horizontal, 16)
        .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
    }
}
