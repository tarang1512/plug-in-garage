import SwiftUI

/// On-device sign-in. Credentials go straight to Stellantis; nothing is sent to
/// our own servers and the password is never stored.
struct LoginView: View {
    @Binding var session: JeepSession?

    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @State private var demoStarted = false

    var body: some View {
        ZStack {
            Theme.appBackground.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Connect your vehicle")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Text("Sign in with your Uconnect account — the same one you use in the official app.")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.top, 40)

                    field("Email", text: $email, secure: false, keyboard: .emailAddress)
                    field("Password", text: $password, secure: true, keyboard: .default)

                    if let error {
                        Text(error)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.danger)
                    }

                    Button {
                        Task { await signIn() }
                    } label: {
                        HStack(spacing: 8) {
                            if busy { ProgressView().tint(.black).scaleEffect(0.8) }
                            Text(busy ? "Signing in…" : "Sign in")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(.black)
                        .background(Capsule().fill(Theme.accent))
                    }
                    .buttonStyle(.plain)
                    .disabled(busy || email.isEmpty || password.isEmpty)
                    .opacity(email.isEmpty || password.isEmpty ? 0.5 : 1)

                    Button {
                        DemoMode.isActive = true
                        withAnimation(Theme.smooth) { session = nil; demoStarted = true }
                    } label: {
                        Text("Preview with sample data")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.accent)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 6) {
                        Label("Your password is sent directly to Stellantis and never stored on this device or any server.",
                                      systemImage: "lock.shield")
                        Label("Requires an active connected-services subscription.", systemImage: "antenna.radiowaves.left.and.right")
                        Label("Not affiliated with Stellantis. Uconnect is a trademark of its owner.", systemImage: "info.circle")
                    }
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.top, 4)

                    Spacer(minLength: 20)
                }
                .padding(.horizontal, 22)
            }
        }
    }

    private func field(_ title: String, text: Binding<String>, secure: Bool, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .tracking(0.6)
                .foregroundStyle(Theme.textTertiary)
            Group {
                if secure {
                    SecureField("", text: text)
                } else {
                    TextField("", text: text)
                        .keyboardType(keyboard)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.hairlineStrong, lineWidth: 1))
            )
        }
    }

    private func signIn() async {
        busy = true
        error = nil
        do {
            let s = try await JeepAuth.shared.login(email: email, password: password)
            withAnimation(Theme.smooth) { session = s }
            password = ""
        } catch {
            self.error = error.localizedDescription
        }
        busy = false
    }
}
