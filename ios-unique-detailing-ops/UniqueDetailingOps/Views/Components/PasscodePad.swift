import SwiftUI

/// Six dots and a phone-style keypad, like the iOS passcode screen.
struct PasscodePad: View {
    @Binding var code: String
    var error: String?
    var biometric: BiometricAuth.Kind? = nil
    var onBiometric: (() -> Void)? = nil
    var onComplete: (String) -> Void

    @State private var shake: CGFloat = 0

    var body: some View {
        VStack(spacing: 22) {
            HStack(spacing: 16) {
                ForEach(0..<AppPasscode.length, id: \.self) { index in
                    Circle()
                        .fill(index < code.count ? Theme.textPrimary : Color.clear)
                        .overlay(Circle().stroke(Theme.textSecondary, lineWidth: 1.5))
                        .frame(width: 14, height: 14)
                }
            }
            .offset(x: shake)
            .accessibilityLabel(L10n.t("Įvesta skaitmenų: \(code.count)", "\(code.count) digits entered", "Введено цифр: \(code.count)"))

            Text(error ?? " ")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.accent)
                .multilineTextAlignment(.center)
                .frame(minHeight: 18)

            VStack(spacing: 14) {
                ForEach([[1, 2, 3], [4, 5, 6], [7, 8, 9]], id: \.self) { row in
                    HStack(spacing: 26) {
                        ForEach(row, id: \.self) { digit in key("\(digit)") }
                    }
                }
                HStack(spacing: 26) {
                    if let biometric, biometric != .none, let onBiometric {
                        Button(action: onBiometric) {
                            Image(systemName: biometric.symbol)
                                .font(.system(size: 26))
                                .foregroundStyle(Theme.textPrimary)
                                .frame(width: 74, height: 74)
                        }
                        .accessibilityLabel(biometric.title)
                    } else {
                        Color.clear.frame(width: 74, height: 74)
                    }
                    key("0")
                    Button {
                        if !code.isEmpty { code.removeLast() }
                    } label: {
                        Image(systemName: "delete.left")
                            .font(.system(size: 22))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 74, height: 74)
                    }
                    .accessibilityLabel(L10n.t("Ištrinti", "Delete", "Удалить"))
                }
            }
        }
        .onChange(of: error) { _, next in
            guard next != nil else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            withAnimation(.spring(response: 0.12, dampingFraction: 0.2)) { shake = 10 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { withAnimation { shake = 0 } }
        }
    }

    private func key(_ digit: String) -> some View {
        Button {
            guard code.count < AppPasscode.length else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            code.append(digit)
            if code.count == AppPasscode.length { onComplete(code) }
        } label: {
            Text(digit)
                .font(.system(size: 30, weight: .regular, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 74, height: 74)
                .background(Theme.surfaceElevated, in: Circle())
        }
        .buttonStyle(.pressable)
    }
}

/// Offered once after sign-in, and from Security: create the 6-digit code.
struct PasscodeSetupSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var isOptional = true

    @State private var first = ""
    @State private var code = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Spacer(minLength: 8)
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.accent)
                Text(first.isEmpty
                     ? L10n.t("Sukurkite 6 skaitmenų kodą", "Create a 6-digit code", "Придумайте 6-значный код")
                     : L10n.t("Pakartokite kodą", "Repeat the code", "Повторите код"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(L10n.t(
                    "Programėlė atsidarys su Face ID arba šiuo kodu — slaptažodžio nereikės kiekvieną kartą.",
                    "The app will open with Face ID or this code — no password every time.",
                    "Приложение будет открываться по Face ID или этому коду — без пароля каждый раз."
                ))
                .font(.system(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

                PasscodePad(code: $code, error: error) { entered in
                    if first.isEmpty {
                        if let problem = AppPasscode.problem(entered) {
                            error = problem.localizedDescription
                            code = ""
                        } else {
                            first = entered
                            code = ""
                            error = nil
                        }
                    } else {
                        do {
                            try store.setPasscode(first, confirmation: entered)
                            if BiometricAuth.available() != .none && !store.settings.isAppLockEnabled {
                                store.setAppLock(true)
                            }
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            dismiss()
                        } catch {
                            self.error = error.localizedDescription
                            first = ""
                            code = ""
                        }
                    }
                }
                Spacer(minLength: 8)
            }
            .frame(maxWidth: .infinity)
            .background(Theme.canvas.ignoresSafeArea())
            .toolbar {
                if isOptional {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(L10n.t("Ne dabar", "Not now", "Не сейчас")) {
                            store.declinePasscode()
                            dismiss()
                        }
                        .foregroundStyle(Theme.textSecondary)
                    }
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(L10n.t("Atšaukti", "Cancel", "Отмена")) { dismiss() }
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
        .interactiveDismissDisabled(isOptional)
        .brandAppearance()
    }
}
