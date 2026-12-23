import SwiftUI

/// Shown when the studio server asks this person to sign in again (their
/// server session ran out or was revoked). Work on the device carries on and
/// nothing local is lost; only synchronisation waits for the password.
struct ServerSignInSheet: View {
    @Environment(AppStore.self) private var store
    @State private var password = ""
    @State private var isWorking = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: "arrow.triangle.2.circlepath.circle")
                                .font(.app(size: 24))
                                .foregroundStyle(Theme.accent)
                            Text(L10n.t("Prisijunkite iš naujo", "Sign in again", "Войдите снова"))
                                .font(.app(size: 19, weight: .bold))
                                .foregroundStyle(Theme.textPrimary)
                            AccentRule(width: 30)
                            Text(L10n.t(
                                "Studijos serveris prašo patvirtinti slaptažodį, kad sinchronizavimas tęstųsi. Duomenys šiame įrenginyje išlieka.",
                                "The studio server asks you to confirm your password so synchronisation can carry on. Nothing on this device is lost.",
                                "Сервер студии просит подтвердить пароль, чтобы синхронизация продолжалась. Данные на устройстве сохраняются."
                            ))
                            .font(.app(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .brandCard(padding: 18)

                        VStack(alignment: .leading, spacing: 12) {
                            Text(store.account?.email ?? "")
                                .font(.app(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                            LabeledTextField(
                                title: L10n.t("Slaptažodis", "Password", "Пароль"),
                                placeholder: "",
                                text: $password,
                                isSecure: true
                            )
                        }
                        .brandCard()

                        if let errorMessage {
                            InlineErrorBanner(message: errorMessage)
                        }
                    }
                    .padding(Theme.gutter)
                    .scrollPageWidth(560)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(
                        title: L10n.t("Prisijungti", "Sign in", "Войти"),
                        systemImage: "person.badge.key",
                        isEnabled: !password.isEmpty && !isWorking
                    ) {
                        submit()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.vertical, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t("Vėliau", "Later", "Позже")) {
                        store.sync.needsServerSignIn = false
                    }
                    .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .interactiveDismissDisabled(isWorking)
    }

    private func submit() {
        guard let email = store.account?.email else { return }
        isWorking = true
        errorMessage = nil
        Task {
            await store.sync.signInOnServer(email: email, password: password)
            isWorking = false
            if store.sync.needsServerSignIn || store.sync.userToken == nil {
                errorMessage = L10n.t(
                    "Neteisingas slaptažodis arba nėra ryšio su serveriu.",
                    "Wrong password, or the server can't be reached.",
                    "Неверный пароль или нет связи с сервером."
                )
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            } else {
                password = ""
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
    }
}
