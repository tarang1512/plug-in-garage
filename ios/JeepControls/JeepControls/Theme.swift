import SwiftUI

// MARK: - Design tokens
//
// One system: four surfaces, three text weights, four accents, one radius scale,
// one type ramp, one card style. Every hardcoded value in the app should reach for
// a token here rather than inventing a number.

enum Theme {

    // MARK: Surfaces
    static let background = Color(red: 0.04, green: 0.04, blue: 0.05)
    static let surface = Color(red: 0.10, green: 0.10, blue: 0.11)
    static let surfaceRaised = Color(red: 0.14, green: 0.14, blue: 0.16)
    static let surfaceSunken = Color(red: 0.07, green: 0.07, blue: 0.08)

    // MARK: Text
    static let textPrimary = Color.white
    static let textSecondary = Color(white: 0.62)
    static let textTertiary = Color(white: 0.42)

    // MARK: Accents
    static let accent = Color(red: 0.25, green: 0.72, blue: 0.98)
    static let success = Color(red: 0.20, green: 0.85, blue: 0.55)
    static let warning = Color(red: 1.00, green: 0.62, blue: 0.16)
    static let danger = Color(red: 0.98, green: 0.28, blue: 0.30)

    // MARK: Radius scale
    // Three steps only. Anything that needs a fourth is a different component.
    static let radiusTile: CGFloat = 14
    static let radiusButton: CGFloat = 16
    static let radiusCard: CGFloat = 22
    static let radiusPill: CGFloat = 999

    // MARK: Hairlines
    // One border strength for every edge in the app.
    static let hairline = Color.white.opacity(0.06)
    static let hairlineStrong = Color.white.opacity(0.10)

    // MARK: Type ramp
    // Rounded numerals for values, plain system for prose.
    enum Text {
        static let micro = Font.system(size: 9, weight: .semibold, design: .rounded)
        static let label = Font.system(size: 11, weight: .semibold, design: .rounded)
        static let body = Font.system(size: 13, weight: .medium)
        static let value = Font.system(size: 15, weight: .semibold, design: .rounded)
        static let title = Font.system(size: 20, weight: .bold, design: .rounded)
        static let display = Font.system(size: 25, weight: .bold, design: .rounded)
        static let overline = Font.system(size: 10, weight: .semibold, design: .rounded)
    }

    // MARK: Motion
    static let springSnappy = Animation.spring(response: 0.32, dampingFraction: 0.72)
    static let springBouncy = Animation.spring(response: 0.45, dampingFraction: 0.58)
    static let smooth = Animation.easeInOut(duration: 0.28)

    // MARK: Ground
    static var appBackground: some View {
        ZStack {
            background
            RadialGradient(
                colors: [Color(red: 0.10, green: 0.13, blue: 0.18), .clear],
                center: .top,
                startRadius: 10,
                endRadius: 520
            )
            .blendMode(.plusLighter)
        }
        .ignoresSafeArea()
    }
}

// MARK: - CardSurface

/// The one card style. Every bordered container in the app uses this.
struct CardSurface<Content: View>: View {
    var padding: CGFloat = 16
    var radius: CGFloat = Theme.radiusCard
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
    }
}

// MARK: - ActionTile

/// Primary action tile: icon over label, gradient fill, real press response.
struct ActionTile: View {
    let title: String
    let icon: String
    let tint: Color
    var isActive: Bool = false
    var compact: Bool = false
    /// False when the vehicle cannot perform this command (capability gate).
    var isEnabled: Bool = true
    /// Require a deliberate press-and-hold instead of a tap. Used for the
   /// movement commands, which should never fire from a glancing touch.
    var holdToFire: Bool = false
    let action: () async -> Void

    @State private var isPressing = false
    @State private var didFire = false

    var body: some View {
        if holdToFire {
            label
                .contentShape(RoundedRectangle(cornerRadius: Theme.radiusButton, style: .continuous))
                .overlay(alignment: .bottom) {
                    if isPressing {
                        Text("hold…")
                            .font(.system(size: 8, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                            .offset(y: 6)
                    }
                }
                .scaleEffect(isPressing ? 0.96 : 1)
                .animation(Theme.springSnappy, value: isPressing)
                .opacity(isEnabled ? 1 : 0.4)
                .onLongPressGesture(minimumDuration: 0.8, maximumDistance: 60) {
                    guard isEnabled else { return }
                    Task {
                        Haptic.success()
                        didFire = true
                        await action()
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        withAnimation(Theme.springSnappy) { didFire = false }
                    }
                } onPressingChanged: { pressing in
                    isPressing = pressing
                }
                .accessibilityHint(Text("Press and hold to activate"))
        } else {
            Button {
                Task {
                    Haptic.tap()
                    didFire = true
                    await action()
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    withAnimation(Theme.springSnappy) { didFire = false }
                }
            } label: {
                label
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
        }
    }

    private var label: some View {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: compact ? 18 : 24, weight: .semibold))
                    .symbolEffect(.bounce, value: didFire)

                Text(title)
                    .font(Theme.Text.label)
                    .tracking(0.2)
            }
            .frame(maxWidth: .infinity, minHeight: compact ? 58 : 76)
            .foregroundStyle(isActive ? .black : .white)
            .background(
                RoundedRectangle(cornerRadius: Theme.radiusButton, style: .continuous)
                    .fill(
                        isActive
                        ? AnyShapeStyle(tint)
                        : AnyShapeStyle(
                            LinearGradient(
                                colors: [tint.opacity(0.30), tint.opacity(0.14)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusButton, style: .continuous)
                    .strokeBorder(tint.opacity(isActive ? 0 : 0.45), lineWidth: 1)
            )
            .shadow(color: tint.opacity(isActive ? 0.45 : 0.0), radius: 14)
            .scaleEffect(isPressing ? 0.94 : (didFire ? 0.97 : 1.0))
            .opacity(isEnabled ? 1 : 0.32)
            .accessibilityLabel(title)
    }
}

// MARK: - StatusRow

struct StatusRow: View {
    let icon: String
    let label: String
    let value: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 22)

            Text(label)
                .font(Theme.Text.body)
                .foregroundStyle(Theme.textSecondary)

            Spacer()

            Text(value)
                .font(Theme.Text.value)
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText())
        }
    }
}

// MARK: - PulseDot

struct PulseDot: View {
    let color: Color
    var active: Bool = true
    @State private var pulsing = false

    var body: some View {
        ZStack {
            if active {
                Circle()
                    .fill(color.opacity(0.35))
                    .frame(width: 18, height: 18)
                    .scaleEffect(pulsing ? 1.5 : 0.8)
                    .opacity(pulsing ? 0 : 0.8)
            }
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
        }
        .onAppear {
            guard active else { return }
            // Respect reduced motion: a status dot that keeps pulsing is the kind of
            // decoration that should stop when the user asked it to.
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) {
                pulsing = true
            }
        }
    }
}

// MARK: - Haptics

@MainActor
enum Haptic {
    static func tap() {
        let g = UIImpactFeedbackGenerator(style: .medium)
        g.impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}
