import SwiftUI

/// Hides vehicle data in the iOS app switcher. Without this, the last thing a
/// user saw (often a mapped home address) is captured in the task switcher.
struct PrivacyShield: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        ZStack {
            content
            if scenePhase != .active {
                ZStack {
                    Theme.appBackground.ignoresSafeArea()
                    VStack(spacing: 10) {
                        Image(systemName: "car.side.fill")
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundStyle(Theme.textTertiary)
                        Text("Locked")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.12), value: scenePhase)
    }
}

extension View {
    func privacyShield() -> some View { modifier(PrivacyShield()) }
}
