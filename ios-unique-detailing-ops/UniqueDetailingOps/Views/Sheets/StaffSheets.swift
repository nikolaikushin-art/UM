import SwiftUI

/// Manager adds a colleague: name, work address, role and a starting password
/// the person must replace at their first sign-in.
struct AddStaffSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var fullName: String = ""
    @State private var email: String = ""
    @State private var role: StaffRole = .master
    @State private var password: String = ""
    @State private var errorMessage: String?

    private var canSave: Bool {
        !fullName.trimmingCharacters(in: .whitespaces).isEmpty
            && !email.trimmingCharacters(in: .whitespaces).isEmpty
            && password.count >= Validator.minPasswordLength
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Darbuotojas", "Staff member", "Сотрудник"))
                            LabeledTextField(
                                title: L10n.t("Vardas ir pavardė", "Full name", "Имя и фамилия"),
                                placeholder: "Eglė Vaitkutė",
                                text: $fullName
                            )
                            LabeledTextField(
                                title: L10n.t("Darbo el. paštas", "Work e-mail", "Рабочий e-mail"),
                                placeholder: "egle@uniquemotorworks.lt",
                                text: $email,
                                isEmail: true
                            )
                        }
                        .brandCard()

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Rolė", "Role", "Роль"))
                            Picker(L10n.t("Rolė", "Role", "Роль"), selection: $role) {
                                ForEach(StaffRole.allCases, id: \.self) { option in
                                    Text(option.title).tag(option)
                                }
                            }
                            .pickerStyle(.segmented)

                            Text(role.subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .brandCard()

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Pradinis slaptažodis", "Starting password", "Стартовый пароль"))

                            LabeledTextField(
                                title: L10n.t("Slaptažodis", "Password", "Пароль"),
                                placeholder: "",
                                text: $password,
                                isSecure: true
                            )

                            if !password.isEmpty {
                                PasswordStrengthBar(password: password)
                            }

                            Button {
                                password = Self.suggestPassword()
                                UISelectionFeedbackGenerator().selectionChanged()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "wand.and.stars")
                                        .font(.system(size: 12))
                                    Text(L10n.t("Sugeneruoti slaptažodį", "Generate password", "Придумать пароль"))
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .foregroundStyle(Theme.accent)
                            }
                            .buttonStyle(.pressable)

                            Text(L10n.t("Perduokite šį slaptažodį darbuotojui asmeniškai. Pirmą kartą prisijungęs jis pakeis jį savuoju — po to slaptažodį žinos tik jis.", "Hand this password to the staff member in person. At first sign-in they replace it with their own — from then on only they know it.", "Передайте этот пароль сотруднику лично. При первом входе он заменит его на свой — после этого пароль будете знать только он."))
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .brandCard()

                        if let errorMessage {
                            InlineErrorBanner(message: errorMessage)
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                    .readablePageWidth(560)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(
                        title: L10n.t("Pridėti darbuotoją", "Add staff member", "Добавить сотрудника"),
                        systemImage: "person.badge.plus",
                        isEnabled: canSave
                    ) {
                        save()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Naujas darbuotojas", "New staff member", "Новый сотрудник"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Atšaukti", "Cancel", "Отмена")) { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
        .presentationContentInteraction(.scrolls)
    }

    private func save() {
        do {
            _ = try store.addStaff(
                fullName: fullName,
                email: email,
                role: role,
                initialPassword: password
            )
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                errorMessage = error.localizedDescription
            }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    /// A readable starting password: two words and digits, easy to say out loud
    /// once and still far beyond guessing.
    static func suggestPassword() -> String {
        let words = ["detail", "polish", "carbon", "ceramic", "chrome", "studio", "garage", "shine"]
        let first = words.randomElement() ?? "studio"
        let second = words.randomElement() ?? "detail"
        let number = Int.random(in: 100...999)
        return "\(first)-\(second)\(number)"
    }
}

/// Issues a new starting password for a colleague who lost theirs.
struct ResetPasswordSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let member: StaffMember

    @State private var password: String = AddStaffSheet.suggestPassword()
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: "key.horizontal.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(Theme.accent)
                            Text(member.fullName)
                                .font(.system(size: 19, weight: .bold))
                                .foregroundStyle(Theme.textPrimary)
                            AccentRule(width: 30)
                            Text("\(member.role.title) · \(member.email)")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .brandCard(padding: 18)

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Naujas pradinis slaptažodis", "New starting password", "Новый стартовый пароль"))

                            LabeledTextField(
                                title: L10n.t("Slaptažodis", "Password", "Пароль"),
                                placeholder: "",
                                text: $password,
                                isSecure: true
                            )

                            if !password.isEmpty {
                                PasswordStrengthBar(password: password)
                            }

                            Button {
                                password = AddStaffSheet.suggestPassword()
                                UISelectionFeedbackGenerator().selectionChanged()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "wand.and.stars")
                                        .font(.system(size: 12))
                                    Text(L10n.t("Sugeneruoti kitą", "Generate another", "Придумать другой"))
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .foregroundStyle(Theme.accent)
                            }
                            .buttonStyle(.pressable)

                            Text(L10n.t("Visos atviros šio darbuotojo sesijos bus užbaigtos. Kitą kartą prisijungdamas jis privalės nustatyti savo slaptažodį.", "All open sessions of this staff member will be ended. At the next sign-in they must set their own password.", "Все открытые сессии этого сотрудника будут завершены. При следующем входе он обязан задать свой пароль."))
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .brandCard()

                        if let errorMessage {
                            InlineErrorBanner(message: errorMessage)
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                    .readablePageWidth(560)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(
                        title: L10n.t("Išduoti slaptažodį", "Issue password", "Выдать пароль"),
                        systemImage: "checkmark.shield",
                        isEnabled: password.count >= Validator.minPasswordLength
                    ) {
                        save()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Slaptažodžio atstatymas", "Password reset", "Сброс пароля"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Atšaukti", "Cancel", "Отмена")) { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
        .presentationContentInteraction(.scrolls)
    }

    private func save() {
        do {
            try store.resetStaffPassword(id: member.id, newPassword: password)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                errorMessage = error.localizedDescription
            }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

/// The signed-in person replaces their own password. Presented as a cover that
/// cannot be dismissed when a manager-issued password is still in use.
struct ChangePasswordSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// True right after a manager issued the password: working is blocked until
    /// the person picks one only they know.
    let isForced: Bool

    @State private var current: String = ""
    @State private var newPassword: String = ""
    @State private var repeatPassword: String = ""
    @State private var errorMessage: String?

    private var canSave: Bool {
        !current.isEmpty && newPassword.count >= Validator.minPasswordLength && !repeatPassword.isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        if isForced {
                            VStack(alignment: .leading, spacing: 10) {
                                Image(systemName: "lock.rotation")
                                    .font(.system(size: 24))
                                    .foregroundStyle(Theme.accent)
                                Text(L10n.t("Nustatykite savo slaptažodį", "Set your own password", "Задайте свой пароль"))
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundStyle(Theme.textPrimary)
                                AccentRule(width: 30)
                                Text(L10n.t("Dabar dirbate su vadovo išduotu slaptažodžiu. Pakeiskite jį savuoju — po to slaptažodį žinosite tik jūs.", "You are using a password issued by a manager. Replace it with your own — from then on only you will know it.", "Сейчас вы работаете под паролем, который выдал руководитель. Замените его на свой — после этого пароль будете знать только вы."))
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .brandCard(padding: 18)
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Slaptažodis", "Password", "Пароль"))
                            LabeledTextField(
                                title: isForced ? L10n.t("Vadovo slaptažodis", "Manager-issued password", "Пароль от руководителя") : L10n.t("Dabartinis slaptažodis", "Current password", "Текущий пароль"),
                                placeholder: "",
                                text: $current,
                                isSecure: true
                            )
                            LabeledTextField(
                                title: L10n.t("Naujas slaptažodis", "New password", "Новый пароль"),
                                placeholder: "",
                                text: $newPassword,
                                isSecure: true
                            )
                            if !newPassword.isEmpty {
                                PasswordStrengthBar(password: newPassword)
                            }
                            LabeledTextField(
                                title: L10n.t("Pakartokite naują slaptažodį", "Repeat the new password", "Повторите новый пароль"),
                                placeholder: "",
                                text: $repeatPassword,
                                isSecure: true
                            )
                        }
                        .brandCard()

                        if let errorMessage {
                            InlineErrorBanner(message: errorMessage)
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                    .readablePageWidth(560)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(
                        title: L10n.t("Išsaugoti slaptažodį", "Save password", "Сохранить пароль"),
                        systemImage: "checkmark.shield",
                        isEnabled: canSave
                    ) {
                        save()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Slaptažodžio keitimas", "Change password", "Смена пароля"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isForced {
                        Button(L10n.t("Atsijungti", "Sign out", "Выйти")) { store.signOut() }
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        Button(L10n.t("Atšaukti", "Cancel", "Отмена")) { dismiss() }
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
        .interactiveDismissDisabled(isForced)
        .presentationContentInteraction(.scrolls)
    }

    private func save() {
        guard newPassword == repeatPassword else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                errorMessage = Validator.ValidationError.passwordsDoNotMatch.localizedDescription
            }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
        }
        do {
            try store.changeOwnPassword(current: current, new: newPassword)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                errorMessage = error.localizedDescription
            }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

/// Labelled input used across the staff sheets.
struct LabeledTextField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var isEmail: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            Group {
                if isSecure {
                    SecureField("", text: $text)
                        .textContentType(.newPassword)
                } else {
                    TextField(
                        "",
                        text: $text,
                        prompt: Text(placeholder).foregroundStyle(Theme.textTertiary)
                    )
                    .keyboardType(isEmail ? .emailAddress : .default)
                    .textContentType(isEmail ? .emailAddress : .name)
                    .textInputAutocapitalization(isEmail ? .never : .words)
                    .autocorrectionDisabled(isEmail)
                }
            }
            .font(.system(size: 16))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
        }
    }
}
