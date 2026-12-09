import SwiftUI

/// Covers the app when the lock is on. Everything behind it stays loaded but
/// invisible until Face ID, Touch ID or the device passcode confirms the person.
struct AppLockView: View {
    @Environment(AppStore.self) private var store

    @State private var isPrompting: Bool = false
    @State private var didFail: Bool = false

    private var kind: BiometricAuth.Kind { BiometricAuth.available() }

    private var subtitle: String {
        let locked = L10n.t("Programėlė užrakinta", "App locked", "Приложение заблокировано")
        guard let name = store.account?.fullName else { return locked }
        return "\(locked) · \(name)"
    }

    var body: some View {
        AuthCard(subtitle: subtitle) {
            if didFail {
                InlineErrorBanner(message: L10n.t("Nepavyko patvirtinti. Bandykite dar kartą.", "Could not confirm. Please try again.", "Не удалось подтвердить. Попробуйте ещё раз."), systemImage: "lock.shield")
            }

            PrimaryActionButton(
                title: L10n.t("Atrakinti su \(kind.title)", "Unlock with \(kind.title)", "Разблокировать через \(kind.title)"),
                systemImage: kind.symbol,
                isEnabled: !isPrompting
            ) {
                unlock()
            }

            AuthLink(title: L10n.t("Atsijungti", "Sign out", "Выйти")) {
                store.signOut()
            }
            .frame(maxWidth: .infinity)
        }
        .task { unlock() }
    }

    private func unlock() {
        guard !isPrompting else { return }
        isPrompting = true
        Task { @MainActor in
            let success = await BiometricAuth.authenticate(reason: L10n.t("Prieiga prie studijos darbo aplinkos", "Access to the studio workspace", "Доступ к рабочему кабинету студии"))
            isPrompting = false
            if success {
                withAnimation(.easeInOut(duration: 0.25)) {
                    store.isLocked = false
                }
                store.touchSession()
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    didFail = true
                }
            }
        }
    }
}
