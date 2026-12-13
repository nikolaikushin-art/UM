import SwiftUI

/// Covers the app when it is locked. Opens with Face ID / Touch ID, or the
/// person's 6-digit code — like a banking app — instead of the full e-mail and
/// password. Five wrong codes sign out completely.
struct AppLockView: View {
    @Environment(AppStore.self) private var store

    @State private var code = ""
    @State private var error: String?
    @State private var isPrompting = false

    private var kind: BiometricAuth.Kind { BiometricAuth.available() }
    private var biometricsAllowed: Bool { store.settings.isAppLockEnabled && kind != .none && kind != .passcode }

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 12)
            BrandMark(height: 40)
            Text(store.account?.fullName ?? "")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Text(store.hasPasscode
                 ? L10n.t("Įveskite kodą", "Enter your code", "Введите код")
                 : L10n.t("Programėlė užrakinta", "App locked", "Приложение заблокировано"))
                .font(.system(size: 15))
                .foregroundStyle(Theme.textSecondary)

            if store.hasPasscode {
                PasscodePad(
                    code: $code,
                    error: error,
                    biometric: biometricsAllowed ? kind : nil,
                    onBiometric: biometricsAllowed ? { biometric() } : nil
                ) { entered in
                    if store.unlock(passcode: entered) {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    } else if store.isSignedIn {
                        let left = AppPasscode.maxAttempts - store.failedPasscodeAttempts
                        error = L10n.t("Neteisingas kodas. Liko bandymų: \(left)", "Wrong code. \(left) attempts left", "Неверный код. Осталось попыток: \(left)")
                    }
                    code = ""
                }
            } else {
                PrimaryActionButton(
                    title: L10n.t("Atrakinti su \(kind.title)", "Unlock with \(kind.title)", "Разблокировать через \(kind.title)"),
                    systemImage: kind.symbol,
                    isEnabled: !isPrompting
                ) { biometric() }
                .padding(.horizontal, 32)
                if let error {
                    InlineErrorBanner(message: error, systemImage: "lock.shield").padding(.horizontal, 32)
                }
            }

            Button(L10n.t("Prisijungti kitu vartotoju", "Sign in as someone else", "Войти под другим пользователем")) {
                store.signOut()
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.textSecondary)
            .padding(.top, 6)
            Spacer(minLength: 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.canvas.ignoresSafeArea())
        .task { if biometricsAllowed || !store.hasPasscode { biometric() } }
    }

    private func biometric() {
        guard !isPrompting else { return }
        isPrompting = true
        Task { @MainActor in
            let success = await BiometricAuth.authenticate(reason: L10n.t("Prieiga prie studijos darbo aplinkos", "Access to the studio workspace", "Доступ к рабочему кабинету студии"))
            isPrompting = false
            if success {
                withAnimation(.easeInOut(duration: 0.25)) { store.unlockWithBiometrics() }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else if !store.hasPasscode {
                error = L10n.t("Nepavyko patvirtinti. Bandykite dar kartą.", "Could not confirm. Please try again.", "Не удалось подтвердить. Попробуйте ещё раз.")
            }
        }
    }
}
