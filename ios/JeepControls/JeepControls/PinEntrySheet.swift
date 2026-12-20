import SwiftUI

/// Asks for the account PIN needed to authorise a remote command.
struct PinEntrySheet: View {
    @Binding var isPresented: Bool
    var onSave: (String, Bool) -> Void      // (pin, remember)

    @State private var pin = ""
    @State private var remember = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Remote PIN")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)

            Text("Your Uconnect account PIN authorises remote commands. It is sent only to Stellantis.")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)

            SecureField("PIN", text: $pin)
                .keyboardType(.numberPad)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 14)
                .frame(height: 50)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.surface)
                )

            Toggle("Remember on this device", isOn: $remember)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .tint(Theme.accent)

            HStack(spacing: 10) {
                Button("Cancel") { isPresented = false }
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)

                Button("Continue") {
                    onSave(pin, remember)
                    isPresented = false
                }
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Capsule().fill(Theme.accent))
                .disabled(pin.count < 4)
                .opacity(pin.count < 4 ? 0.5 : 1)
            }
            .buttonStyle(.plain)
        }
        .padding(22)
        .presentationDetents([.height(320)])
        .presentationDragIndicator(.visible)
        .background(Theme.appBackground)
    }
}
