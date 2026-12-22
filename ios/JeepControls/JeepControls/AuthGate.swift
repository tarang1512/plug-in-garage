import SwiftUI
import Foundation

/// Whether this build requires the user to sign in with their own Uconnect
/// account before showing vehicle data.
///
/// Personal builds (the owner's and family) talk to the pre-authenticated
/// backend and stay unchanged. The public build is compiled with
/// `-D REQUIRE_LOGIN`.


/// Wraps the app content: in public builds a valid session is mandatory.
struct AuthGate<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var session: JeepSession?
    /// True while the stored session is being checked or renewed, so the login
    /// screen never flashes while credentials are still recoverable.
    @State private var restoring = LoginGate.required

    var body: some View {
        contentOrLogin
            .task {
                guard LoginGate.required, session == nil else {
                    restoring = false
                    return
                }
                // Fast path: credentials still valid.
                if let valid = JeepAuth.storedSession() {
                    session = valid
                    restoring = false
                    return
                }
                // Slow path: credentials expired but the Gigya login token is
                // stored, so they can be minted again without asking the user.
                // This used to be skipped entirely because this view never ran
                // the main screen's refresh, which is why the app signed the
                // owner out roughly every hour.
                if let stale = JeepAuth.storedAnySession(),
                   let renewed = await JeepAuth.shared.refreshIfPossible(stale) {
                    await JeepAPILogger.shared.log("session restored without sign-in")
                    session = renewed
                } else {
                    await JeepAPILogger.shared.log("session unrecoverable — sign-in required")
                }
                restoring = false
            }
            // FIXED: Listen for sign-out notification to return to login screen
            .onReceive(NotificationCenter.default.publisher(for: .init("JeepSignOutComplete"))) { _ in
                session = nil
                restoring = true
                // Re-check session after brief delay
                Task {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    if JeepAuth.storedSession() == nil {
                        restoring = false
                    }
                }
            }
    }

    @ViewBuilder private var contentOrLogin: some View {
        if restoring {
            ZStack {
                Theme.appBackground
                ProgressView().tint(Theme.textTertiary)
            }
        } else if !LoginGate.required {
            content()
        } else if let session {
            content()
                .environment(\.jeepSession, session)
        } else if DemoMode.isActive {
            content()
        } else {
            LoginView(session: $session)
        }
    }
}

private struct JeepSessionKey: EnvironmentKey {
    static let defaultValue: JeepSession? = nil
}

extension EnvironmentValues {
    var jeepSession: JeepSession? {
        get { self[JeepSessionKey.self] }
        set { self[JeepSessionKey.self] = newValue }
    }
}
