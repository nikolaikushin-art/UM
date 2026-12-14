import SwiftUI

/// Staff sign-in, in two short steps: e-mail → Next, then password → Sign in.
/// A wrong password and an unknown address give the same answer, so the form
/// never reveals who works here. Same flow on web and Android.
struct SignInView: View {
    @Environment(AppStore.self) private var store

    @State private var email: String = ""
    @State private var password: String = ""
    @State private var asksPassword: Bool = false
    @State private var showsPassword: Bool = false
    @State private var errorMessage: String?
    @State private var isSubmitting: Bool = false
    @State private var isLinking: Bool = false
    @State private var passkeys = PasskeyService()

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespaces) }

    private var emailLooksValid: Bool {
        trimmedEmail.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil
    }

    var body: some View {
        if isLinking && store.sync.config == nil {
            // A device not yet linked to the studio has no accounts to check
            // against: one quiet link pairs it with the code the manager provides.
            AuthCard(subtitle: L10n.t("Susieti įrenginį su studija", "Link this device to the studio", "Подключить устройство к студии")) {
                JoinWithCodeForm()
                AuthLink(title: L10n.t("Atgal", "Back", "Назад")) { isLinking = false }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            signInCard
        }
    }

    private var signInCard: some View {
        AuthCard {
            Color.clear.frame(height: 0).onAppear {
                // Remember who signed in last, like Apple's own sign-in screens.
                if email.isEmpty, let last = UserDefaults.standard.string(forKey: "lastSignInEmail") { email = last }
            }
            if let notice = store.lastSignOutNotice, errorMessage == nil {
                InlineErrorBanner(message: notice, systemImage: "info.circle")
            }
            if let errorMessage {
                InlineErrorBanner(message: errorMessage)
            }
            if store.lockoutRemaining > 0 {
                InlineErrorBanner(
                    message: L10n.t("Per daug bandymų. Pakartokite po \(store.lockoutRemaining) s.", "Too many attempts. Try again in \(store.lockoutRemaining) s.", "Слишком много попыток. Повторите через \(store.lockoutRemaining) с."),
                    systemImage: "lock.shield"
                )
            }

            if asksPassword {
                passwordStep
            } else {
                emailStep
            }

            if !store.passkeys.isEmpty {
                Button {
                    signInWithPasskey()
                } label: {
                    Label(L10n.t("Prisijungti su passkey", "Sign in with a passkey", "Войти с passkey"), systemImage: "faceid")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .foregroundStyle(Theme.textPrimary)
                        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.divider, lineWidth: 1) }
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting || store.lockoutRemaining > 0)
                .accessibilityIdentifier("passkey.signIn")
            }

            Text(L10n.t("Prieiga tik vadovo pakvietimu", "Access by manager invitation only", "Доступ только по приглашению руководителя"))
                .font(.system(size: 13))
                .foregroundStyle(Theme.textTertiary)
                .frame(maxWidth: .infinity)
            Text(L10n.t("Versija", "Version", "Версия") + " " + AppStore.appVersion)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("signIn.version")

            if store.sync.config == nil {
                AuthLink(title: L10n.t("Susieti įrenginį", "Link this device", "Подключить устройство")) { isLinking = true }
                    .frame(maxWidth: .infinity)
            }

        }
        .animation(.easeInOut(duration: 0.2), value: asksPassword)
    }

    private var emailStep: some View {
        VStack(spacing: 16) {
            AuthField(
                title: L10n.t("El. paštas", "E-mail", "Почта"),
                text: $email,
                placeholder: "vardas@uniquemotorworks.lt",
                contentType: .username,
                keyboard: .emailAddress,
                onSubmit: next
            )
            .onChange(of: email) { _, _ in errorMessage = nil }

            PrimaryActionButton(
                title: L10n.t("Toliau", "Next", "Далее"),
                systemImage: "arrow.right",
                isEnabled: !trimmedEmail.isEmpty
            ) {
                next()
            }
        }
    }

    private var passwordStep: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                Text(trimmedEmail)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                AuthLink(title: L10n.t("Keisti", "Change", "Изменить")) {
                    asksPassword = false
                    password = ""
                    errorMessage = nil
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .frame(minHeight: 52)
            .background(Theme.canvas, in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.divider, lineWidth: 1)
            }

            AuthField(
                title: L10n.t("Slaptažodis", "Password", "Пароль"),
                text: $password,
                placeholder: L10n.t("Įveskite slaptažodį", "Enter password", "Введите пароль"),
                isSecure: !showsPassword,
                contentType: .password,
                trailing: (
                    title: showsPassword ? L10n.t("Slėpti", "Hide", "Скрыть") : L10n.t("Rodyti", "Show", "Показать"),
                    action: { showsPassword.toggle() }
                ),
                onSubmit: submit
            )
            .onChange(of: password) { _, _ in errorMessage = nil }

            PrimaryActionButton(
                title: isSubmitting ? L10n.t("Tikrinama…", "Checking…", "Проверяем…") : L10n.t("Prisijungti", "Sign in", "Войти"),
                systemImage: "arrow.right",
                isEnabled: !password.isEmpty && !isSubmitting && store.lockoutRemaining == 0
            ) {
                submit()
            }
        }
    }

    private func next() {
        guard !trimmedEmail.isEmpty else { return }
        if emailLooksValid {
            errorMessage = nil
            asksPassword = true
        } else {
            errorMessage = L10n.t("Patikrinkite el. pašto adresą.", "Check the e-mail address.", "Проверьте адрес почты.")
        }
    }

    private func signInWithPasskey() {
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        Task {
            do {
                try await store.signInWithPasskey(service: passkeys, deviceName: UIDevice.current.name)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } catch PasskeyService.PasskeyError.cancelled {
                // The person closed the Face ID sheet: nothing to report.
            } catch {
                errorMessage = L10n.t("Passkey patikrinti nepavyko. Prisijunkite slaptažodžiu.", "The passkey could not be verified. Sign in with your password.", "Не удалось проверить passkey. Войдите по паролю.")
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
            isSubmitting = false
        }
    }

    private func submit() {
        guard !password.isEmpty, !isSubmitting else { return }
        isSubmitting = true
        do {
            try store.signIn(email: trimmedEmail, password: password, deviceName: UIDevice.current.name)
            UserDefaults.standard.set(trimmedEmail, forKey: "lastSignInEmail")
            store.clearSignOutNotice()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                errorMessage = error.localizedDescription
            }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        isSubmitting = false
    }
}
