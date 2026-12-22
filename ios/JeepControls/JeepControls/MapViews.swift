import SwiftUI
import MapKit

// MARK: - Animated vehicle pin

struct JeepPin: View {
    var radar: Bool
    var dropped: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.accent.opacity(0.20))
                .frame(width: 46, height: 46)
                .scaleEffect(radar ? 1.8 : 0.7)
                .opacity(radar ? 0 : 0.9)

            Circle()
                .fill(Theme.accent.opacity(0.28))
                .frame(width: 34, height: 34)
                .overlay(Circle().strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1))

            Image(systemName: "car.side.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
        }
        .scaleEffect(dropped ? 1 : 0.4)
        .opacity(dropped ? 1 : 0)
        .shadow(color: Theme.accent.opacity(0.6), radius: 10)
    }
}

// MARK: - Mini map embedded in Vehicle tab

struct MiniMapCard: View {
    let lat: Double
    let lon: Double
    var address: String
    var onTap: () -> Void
    var freshness: String?
    var isStale: Bool = false

    @State private var radar = false
    @State private var appeared = false

    private var coord: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    var body: some View {
        Button {
            Haptic.tap()
            onTap()
        } label: {
            ZStack(alignment: .bottomLeading) {
                Map(initialPosition: .region(MKCoordinateRegion(
                    center: coord,
                    span: MKCoordinateSpan(latitudeDelta: 0.0035, longitudeDelta: 0.0035)
                )), interactionModes: []) {
                    Annotation("", coordinate: coord) {
                        JeepPin(radar: radar, dropped: appeared)
                            .offset(y: -22)
                    }
                }
                    .mapStyle(.standard(elevation: .realistic))
                // Card stays 130pt: the annotation is nudged up in its own frame instead
                // of making the card taller, so the controls below never get pushed off.
                .frame(height: 130)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
                .allowsHitTesting(false)

                if let freshness {
                    HStack(spacing: 4) {
                        Image(systemName: isStale ? "clock.badge.exclamationmark" : "clock")
                            .font(.system(size: 8, weight: .bold))
                        Text(freshness)
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(isStale ? Theme.warning : .white.opacity(0.9))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(
                        (isStale ? Theme.warning : Color.white).opacity(0.25), lineWidth: 1))
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.75)],
                    startPoint: .center, endPoint: .bottom)

                HStack(spacing: 7) {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.accent)
                        .layoutPriority(1)
                    Text(address)
                        .font(Theme.Text.label)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .minimumScaleFactor(0.8)
                        .layoutPriority(0)
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .layoutPriority(1)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
                .background(
                    LinearGradient(colors: [.clear, Color.black.opacity(0.55)],
                                   startPoint: .top, endPoint: .bottom)
                        .padding(.top, -14)
                )
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
        }
        .buttonStyle(.plain)
        .task {
            withAnimation(Theme.springBouncy) { appeared = true }
            if !UIAccessibility.isReduceMotionEnabled {
                withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                    radar = true
                }
            }
        }
    }
}

// MARK: - Full map sheet

struct MapSheet: View {
    let lat: Double
    let lon: Double
    @Environment(\.dismiss) private var dismiss

    @State private var position: MapCameraPosition
    @State private var appeared = false
    @State private var pinDrop = false
    @State private var radar = false
    @State private var placeName: String = "Locating…"
    @State private var freshness: String?
    @State private var isStale = false
    @State private var isApprox = false

    private var coord: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    init(lat: Double, lon: Double, freshness: String? = nil, isStale: Bool = false, isApprox: Bool = false) {
        self.lat = lat
        self.lon = lon
        _freshness = State(initialValue: freshness)
        _isStale = State(initialValue: isStale)
        _isApprox = State(initialValue: isApprox)
        _position = State(initialValue: .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: lat, longitude: lon),
            span: MKCoordinateSpan(latitudeDelta: 0.004, longitudeDelta: 0.004)
        )))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Map(position: $position, interactionModes: [.pan, .zoom]) {
                Annotation("Jeep", coordinate: coord) {
                    JeepPin(radar: radar, dropped: pinDrop)
                }
            }
            .mapStyle(.standard(elevation: .realistic))
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                topBar.padding(.horizontal, 16).padding(.top, 8)
            }
            .overlay(alignment: .topTrailing) {
                mapControls.padding(.trailing, 16).padding(.top, 68)
            }

            infoCard
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .offset(y: appeared ? 0 : 40)
                .opacity(appeared ? 1 : 0)
        }
        .preferredColorScheme(.dark)
        .task {
            withAnimation(Theme.springBouncy.delay(0.1)) {
                appeared = true
                pinDrop = true
            }
            if !UIAccessibility.isReduceMotionEnabled {
                withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                    radar = true
                }
            } else {
                radar = true
            }
            await resolvePlace()
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                Haptic.tap()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Spacer()

            HStack(spacing: 5) {
                Circle().fill(Theme.success).frame(width: 6, height: 6)
                Text("Last known")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        }
    }

    private var mapControls: some View {
        VStack(spacing: 8) {
            mapButton("location.fill") {
                withAnimation(Theme.springSnappy) {
                    position = .region(MKCoordinateRegion(
                        center: coord,
                        span: MKCoordinateSpan(latitudeDelta: 0.004, longitudeDelta: 0.004)))
                }
            }
            mapButton("plus.magnifyingglass") {
                withAnimation(Theme.smooth) {
                    position = .region(MKCoordinateRegion(
                        center: coord,
                        span: MKCoordinateSpan(latitudeDelta: 0.0015, longitudeDelta: 0.0015)))
                }
            }
        }
    }

    private func mapButton(_ icon: String, _ act: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            act()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 34, height: 34)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var infoCard: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "mappin.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.accent)

                VStack(alignment: .leading, spacing: 3) {
                    Text(placeName)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(String(format: "%.5f, %.5f", lat, lon))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.textTertiary)

                    if let freshness {
                        HStack(spacing: 4) {
                            Image(systemName: isStale ? "clock.badge.exclamationmark" : "clock")
                                .font(.system(size: 9, weight: .semibold))
                            Text(freshness)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                            if isApprox {
                                Text("· approx")
                                    .font(.system(size: 10, weight: .medium, design: .rounded))
                            }
                        }
                        .foregroundStyle(isStale ? Theme.warning : Theme.textTertiary)
                    }
                }
                Spacer(minLength: 0)
            }

            Divider().overlay(Theme.hairlineStrong)

            HStack(spacing: 8) {
                actionButton("Directions", "arrow.triangle.turn.up.right.diamond.fill", Theme.accent) {
                    if let url = URL(string: "http://maps.apple.com/?daddr=\(lat),\(lon)&dirflg=d") {
                        UIApplication.shared.open(url)
                    }
                }
                actionButton("Share", "square.and.arrow.up", Theme.textSecondary) {
                    shareLocation()
                }
                actionButton("Copy", "doc.on.doc", Theme.textSecondary) {
                    UIPasteboard.general.string = String(format: "%.6f, %.6f", lat, lon)
                    Haptic.success()
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.4), radius: 20, y: 8)
    }

    private func actionButton(_ title: String, _ icon: String, _ tint: Color,
                              _ act: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            act()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: Theme.radiusTile, style: .continuous)
                .fill(tint.opacity(0.12)))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusTile, style: .continuous)
                .strokeBorder(tint.opacity(0.28), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func shareLocation() {
        let text = addressString.isEmpty
            ? String(format: "My Jeep is at %.6f, %.6f", lat, lon)
            : "My Jeep is at \(addressString)"
        let av = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController {
            root.present(av, animated: true)
        }
    }

    private var addressString: String {
        placeName.contains("Locating") || placeName.contains("Vehicle location") ? "" : placeName
    }

    private func resolvePlace() async {
        let name = await AddressResolver.resolve(lat: lat, lon: lon)
        withAnimation(Theme.smooth) { placeName = name }
    }
}

// MARK: - Shared reverse geocoder

enum AddressResolver {
    /// Returns a two-line street address, or a graceful fallback.
    static func resolve(lat: Double, lon: Double) async -> String {
        let geocoder = CLGeocoder()
        defer { geocoder.cancelGeocode() }
        do {
            let marks = try await geocoder.reverseGeocodeLocation(
                CLLocation(latitude: lat, longitude: lon))
            guard let m = marks.first else { return "Vehicle location" }

            let street = [m.subThoroughfare, m.thoroughfare]
                .compactMap { $0 }
                .joined(separator: " ")
            let city = [m.locality, m.administrativeArea]
                .compactMap { $0 }
                .joined(separator: ", ")
            let zip = m.postalCode ?? ""

            if !street.isEmpty && !city.isEmpty {
                return zip.isEmpty ? "\(street)\n\(city)" : "\(street)\n\(city) \(zip)"
            }
            if !city.isEmpty { return city }
            if !street.isEmpty { return street }
            return "Vehicle location"
        } catch {
            return "Vehicle location"
        }
    }

    /// Single-line variant for tight spaces like the mini map caption.
    static func short(lat: Double, lon: Double) async -> String {
        let full = await resolve(lat: lat, lon: lon)
        return full.replacingOccurrences(of: "\n", with: ", ")
    }
}
