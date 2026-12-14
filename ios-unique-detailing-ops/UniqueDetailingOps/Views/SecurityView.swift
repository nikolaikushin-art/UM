import SwiftUI

/// Studio → Security and data. One calm screen that holds everything the
/// operator needs: where data lives, who is signed in where, consents,
/// notifications, legal documents, the action journal and data requests.
struct SecurityView: View {
    @Environment(AppStore.self) private var store

    @State private var isShowingPolicy: Bool = false
    @State private var isShowingTerms: Bool = false
    @State private var isConfirmingDelete: Bool = false
    @State private var exportPayload: ExportPayload?
    @State private var revokeCandidate: SessionRecord?
    @State private var errorMessage: String?
    /// Step-up confirmation before the account is wiped from the device.
    @State private var isConfirmingCode: Bool = false
    @State private var isChangingPassword: Bool = false
    @State private var passkeyService = PasskeyService()
    @State private var passkeyNotice: (ok: Bool, text: String)?

    private var biometric: BiometricAuth.Kind { BiometricAuth.available() }

    @State private var isSettingPasscode = false

    var body: some View {
        Group {
            ScrollView {
                VStack(spacing: 14) {
                    if let errorMessage {
                        InlineErrorBanner(message: errorMessage)
                    }
                    securityOverviewCard
                    storageCard
                    passwordCard
                    passkeyCard
                    lockCard
                    sessionsCard
                    consentCard
                    notificationsCard
                    languageCard
                    documentsCard
                    if store.can(.complianceRead) {
                        complianceCard
                    }
                    if store.can(.auditRead) {
                        journalCard
                    }
                    dataCard
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .readablePageWidth(720)
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle(L10n.t("Saugumas ir duomenys", "Security and data", "Безопасность и данные"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(isPresented: $isChangingPassword) { ChangePasswordSheet(isForced: false) }
        .sheet(isPresented: $isShowingPolicy) { LegalDocumentSheet(document: .privacy) }
        .sheet(isPresented: $isShowingTerms) { LegalDocumentSheet(document: .terms) }
        .sheet(item: $exportPayload) { payload in
            ExportPreviewSheet(payload: payload)
        }
        .confirmationDialog(
            L10n.t("Baigti sesiją šiame įrenginyje?", "End the session on this device?", "Завершить сессию на этом устройстве?"),
            isPresented: Binding(
                get: { revokeCandidate != nil },
                set: { if !$0 { revokeCandidate = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(L10n.t("Baigti", "End", "Завершить"), role: .destructive) {
                if let session = revokeCandidate {
                    store.revokeSession(id: session.id)
                }
                revokeCandidate = nil
            }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) { revokeCandidate = nil }
        } message: {
            Text(revokeCandidate?.deviceName ?? "")
        }
        .confirmationDialog(
            L10n.t("Ištrinti paskyrą?", "Delete your account?", "Удалить аккаунт?"),
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button(L10n.t("Ištrinti paskyrą", "Delete account", "Удалить аккаунт"), role: .destructive) {
                store.deleteAccountFromDevice()
            }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) {}
        } message: {
            Text(deletionExplanation)
        }
    }

    /// States exactly what disappears and what stays. The wording is deliberate:
    /// the sign-in identity really is destroyed, while business records are kept
    /// because the studio must retain them — promising otherwise would be false.
    private var deletionExplanation: String {
        let base = L10n.t(
            "Jūsų prisijungimas, slaptažodis ir sutikimai bus ištrinti — prisijungti šiuo adresu nebebus galima. Užsakymai, mokėjimai ir veiksmų žurnalas išliks: tai studijos buhalteriniai dokumentai, kuriuos ji privalo saugoti.", "Your sign-in, password and consents will be deleted — this address will no longer open the app. Orders, payments and the action journal stay: they are the studio's accounting records, which it is required to keep.", "Ваш вход, пароль и согласия будут удалены — войти под этим адресом больше нельзя. Заказы, платежи и журнал действий останутся: это бухгалтерские документы студии, которые она обязана хранить."
        )
        guard store.isLastManagerAccount else { return base }
        return base + "\n\n" + L10n.t(
            "Tai vienintelis vadovas. Ištrynus programėlė paprašys iš naujo sukurti savininko paskyrą.", "This is the only manager. After deletion the app will ask for an owner account to be created again.", "Это единственный руководитель. После удаления приложение попросит создать аккаунт владельца заново."
        )
    }

    // MARK: - Security overview

    /// The score is the sum of checks that genuinely passed — switch the app
    /// lock off and it drops on the next visit. Each failing check states what
    /// to do about it, so the number is never decoration.
    private var securityOverviewCard: some View {
        let checks = store.securityChecks
        let score = store.securityScore
        let failing = checks.filter { !$0.isPassing }

        return VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: L10n.t("Apsaugos lygis", "Security", "Защищённость"))

            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(score)")
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(scoreTint(score))
                    Text(L10n.t("iš 100", "out of 100", "из 100"))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    BrandProgressBar(value: Double(score) / 100, height: 6, tint: scoreTint(score))
                    Text(L10n.t(
                        "Atlikta patikrų: \(checks.filter(\.isPassing).count) iš \(checks.count)", "\(checks.filter(\.isPassing).count) of \(checks.count) checks passed", "Выполнено \(checks.filter(\.isPassing).count) из \(checks.count) проверок"
                    ))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                }
            }

            if failing.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.success)
                    Text(L10n.t("Visos patikros atliktos.", "All checks passed.", "Все проверки пройдены."))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(failing.enumerated()), id: \.element.id) { index, check in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "exclamationmark.circle")
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.warning)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(check.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(check.hint)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 8)

                        if index < failing.count - 1 {
                            Divider().background(Theme.divider)
                        }
                    }
                }
            }
        }
        .brandCard(padding: 16)
    }

    private func scoreTint(_ score: Int) -> Color {
        if score >= 85 { return Theme.success }
        if score >= 60 { return Theme.warning }
        return Theme.accent
    }

    // MARK: - Where data lives

    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Kur saugomi duomenys", "Where data is stored", "Где хранятся данные"))

            Text(store.backend.dataResidency)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider().background(Theme.divider)

            InfoRow(symbol: "internaldrive", title: L10n.t("Saugykla", "Storage", "Хранилище"), value: store.backend.displayName)
            InfoRow(symbol: "key.fill", title: L10n.t("Prisijungimas ir sesija", "Sign-in and session", "Вход и сессия"), value: L10n.t("Įrenginio Keychain", "Device Keychain", "Keychain устройства"))
            InfoRow(symbol: "creditcard", title: L10n.t("Mokėjimų priėmimas", "Take payments", "Приём оплат"), value: store.paymentProvider.displayName)
            InfoRow(symbol: "envelope", title: L10n.t("Sąskaitų siuntimas", "Invoice delivery", "Отправка счетов"), value: store.mailTransport.displayName)
            InfoRow(symbol: "number", title: L10n.t("Programėlės versija", "App version", "Версия приложения"), value: AppStore.appVersion)
        }
        .brandCard(padding: 16)
    }

    // MARK: - Password

    private var passwordCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Slaptažodis", "Password", "Пароль"))

            Text(L10n.t(
                "Slaptažodis saugomas apsaugota forma ir negali būti perskaitytas atgal — nei vadovo, nei kūrėjo.", "Your password is stored in a protected form and cannot be read back — not by a manager, not by a developer.", "Пароль хранится в защищённом виде и не читается обратно — ни руководителем, ни разработчиком."
            ))
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            Divider().background(Theme.divider)

            Button {
                isChangingPassword = true
            } label: {
                actionRow(
                    symbol: "key.horizontal",
                    title: L10n.t("Keisti slaptažodį", "Change password", "Сменить пароль"),
                    subtitle: L10n.t(
                        "Reikės dabartinio slaptažodžio", "Your current password is required", "Потребуется текущий пароль"
                    ),
                    tint: Theme.textPrimary
                )
            }
            .buttonStyle(.pressable)
        }
        .brandCard()
    }

    // MARK: - Passkeys

    private var myPasskeys: [PasskeyRecord] {
        guard let email = store.account?.email.lowercased() else { return [] }
        return store.passkeys.filter { $0.email == email }
    }

    private var passkeyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Passkeys")
            Text(L10n.t(
                "Prisijungimas su Face ID — be slaptažodžio. Tas pats passkey tinka ir naršyklėje. Slaptažodis lieka atsarginiu būdu.",
                "Sign in with Face ID — no password. The same passkey works in the browser too. The password stays as the fallback.",
                "Вход по Face ID — без пароля. Тот же passkey работает и в браузере. Пароль остаётся запасным способом."
            ))
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            ForEach(myPasskeys) { record in
                HStack(spacing: 10) {
                    Image(systemName: "person.badge.key")
                        .foregroundStyle(Theme.textSecondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.deviceName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(Formatters.historyDate(record.createdAt))
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    Spacer()
                    Button(L10n.t("Pašalinti", "Remove", "Удалить"), role: .destructive) {
                        store.removePasskey(id: record.id)
                    }
                    .font(.system(size: 13, weight: .semibold))
                }
            }

            if let passkeyNotice {
                Text(passkeyNotice.text)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(passkeyNotice.ok ? Theme.success : Theme.accent)
            }

            Divider().background(Theme.divider)

            Button {
                Task {
                    do {
                        try await store.addPasskey(service: passkeyService, deviceName: UIDevice.current.name)
                        passkeyNotice = (true, L10n.t("Passkey pridėtas. Kitą kartą prisijunkite su Face ID.", "Passkey added. Sign in with Face ID next time.", "Passkey добавлен. В следующий раз входите по Face ID."))
                    } catch PasskeyService.PasskeyError.cancelled {
                        passkeyNotice = nil
                    } catch {
                        passkeyNotice = (false, L10n.t("Passkey nesukurtas.", "The passkey was not created.", "Passkey не создан."))
                    }
                }
            } label: {
                actionRow(
                    symbol: "faceid",
                    title: L10n.t("Pridėti passkey", "Add a passkey", "Добавить passkey"),
                    subtitle: L10n.t("Face ID šiame įrenginyje", "Face ID on this device", "Face ID на этом устройстве"),
                    tint: Theme.textPrimary
                )
            }
            .buttonStyle(.pressable)
            .accessibilityIdentifier("passkey.add")
        }
        .brandCard()
    }

    // MARK: - App lock

    private var lockCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Greitas atrakinimas", "Quick unlock", "Быстрая разблокировка"))
            Text(L10n.t(
                "Slaptažodis reikalingas kartą per 30 dienų. Kasdien programėlė atsidaro su Face ID arba 6 skaitmenų kodu; po minutės kitoje programėlėje ji užsirakina.",
                "The password is needed once every 30 days. Day to day the app opens with Face ID or a 6-digit code; it locks after a minute in another app.",
                "Пароль нужен раз в 30 дней. Каждый день приложение открывается по Face ID или 6-значному коду; через минуту в другом приложении оно блокируется."
            ))
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            Button {
                isSettingPasscode = true
            } label: {
                actionRow(
                    symbol: "circle.grid.3x3.fill",
                    title: store.hasPasscode
                        ? L10n.t("Keisti kodą", "Change code", "Сменить код")
                        : L10n.t("Sukurti 6 skaitmenų kodą", "Create a 6-digit code", "Создать 6-значный код"),
                    subtitle: store.hasPasscode
                        ? L10n.t("Kodas nustatytas šiame įrenginyje", "Code set on this device", "Код установлен на этом устройстве")
                        : L10n.t("Atrakinti be slaptažodžio", "Unlock without the password", "Открывать без пароля"),
                    tint: Theme.textPrimary
                )
            }
            .buttonStyle(.pressable)
            .accessibilityIdentifier("passcode.set")

            if store.hasPasscode {
                Button(role: .destructive) {
                    store.removePasscode()
                } label: {
                    Text(L10n.t("Pašalinti kodą", "Remove code", "Удалить код"))
                        .font(.system(size: 14, weight: .semibold))
                }
            }

            if biometric != .none && biometric != .passcode {
                Toggle(isOn: Binding(
                    get: { store.settings.isAppLockEnabled },
                    set: { store.setAppLock($0) }
                )) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L10n.t("Atrakinti su \(biometric.title)", "Unlock with \(biometric.title)", "Разблокировка через \(biometric.title)"))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(L10n.t("Biometriją apdoroja iOS, programėlė jos negauna.", "Biometrics are handled by iOS; the app never receives them.", "Биометрию обрабатывает iOS, приложение её не получает."))
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .tint(Theme.accent)
            }
        }
        .brandCard(padding: 16)
        .sheet(isPresented: $isSettingPasscode) {
            PasscodeSetupSheet(isOptional: false)
        }
    }

    // MARK: - Sessions

    private var sessionsCard: some View {
        let sessions = store.accountSessions.prefix(6)

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Aktyvūs prisijungimai", "Active sign-ins", "Активные входы"), trailing: L10n.t("Aktyvių: \(store.accountSessions.filter(\.isActive).count)", "\(store.accountSessions.filter(\.isActive).count) active", "\(store.accountSessions.filter(\.isActive).count) активных"))

            if sessions.isEmpty {
                Text(L10n.t("Prisijungimų įrašų nėra.", "No sign-in records.", "Записей о входах нет."))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                        sessionRow(session)
                        if index < sessions.count - 1 {
                            Divider().background(Theme.divider)
                        }
                    }
                }
            }
        }
        .brandCard()
    }

    private func sessionRow(_ session: SessionRecord) -> some View {
        let isCurrent = session.id == store.currentSessionID

        return HStack(spacing: 12) {
            Image(systemName: session.platform == "iOS" ? "iphone" : "desktopcomputer")
                .font(.system(size: 15))
                .foregroundStyle(session.isActive ? Theme.textPrimary : Theme.textTertiary)
                .frame(width: 34, height: 34)
                .background(Theme.surfaceElevated, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(session.deviceName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    if isCurrent {
                        Text(L10n.t("šis įrenginys", "this device", "это устройство"))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.success)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.success.opacity(0.15), in: Capsule())
                    }
                }
                Text(session.isActive
                     ? L10n.t("Aktyvumas: \(Formatters.historyDate(session.lastActiveAt))", "Active: \(Formatters.historyDate(session.lastActiveAt))", "Активность: \(Formatters.historyDate(session.lastActiveAt))")
                     : L10n.t("Baigta \(Formatters.historyDate(session.revokedAt ?? session.lastActiveAt))", "Ended \(Formatters.historyDate(session.revokedAt ?? session.lastActiveAt))", "Завершена \(Formatters.historyDate(session.revokedAt ?? session.lastActiveAt))"))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
            }

            Spacer(minLength: 6)

            if session.isActive {
                Button {
                    revokeCandidate = session
                } label: {
                    Text(L10n.t("Baigti", "End", "Завершить"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(.vertical, 9)
    }

    // MARK: - Consents

    private var consentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Sutikimai", "Consents", "Согласия"), trailing: L10n.t("Redakcija \(AppStore.policyVersion)", "Revision \(AppStore.policyVersion)", "Редакция \(AppStore.policyVersion)"))

            VStack(spacing: 0) {
                ForEach(Array(ConsentType.allCases.enumerated()), id: \.element) { index, type in
                    consentRow(type)
                    if index < ConsentType.allCases.count - 1 {
                        Divider().background(Theme.divider)
                    }
                }
            }
        }
        .brandCard()
    }

    private func consentRow(_ type: ConsentType) -> some View {
        let record = store.activeConsent(type)

        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(type.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(record.map { L10n.t("Duota \(Formatters.historyDate($0.grantedAt))", "Given \(Formatters.historyDate($0.grantedAt))", "Дано \(Formatters.historyDate($0.grantedAt))") } ?? L10n.t("Neduota", "Not given", "Не дано"))
                    .font(.system(size: 11))
                    .foregroundStyle(record == nil ? Theme.textTertiary : Theme.success)
            }

            Spacer(minLength: 8)

            if type.isRequired {
                Text(L10n.t("privaloma", "required", "обязательно"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.textTertiary)
            } else {
                Toggle("", isOn: Binding(
                    get: { store.hasConsent(type) },
                    set: { isOn in
                        if isOn {
                            store.grantConsent(type, source: "settings")
                        } else {
                            store.revokeConsent(type)
                        }
                    }
                ))
                .labelsHidden()
                .tint(Theme.accent)
            }
        }
        .padding(.vertical, 9)
    }

    // MARK: - Notifications

    private var notificationsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Pranešimai", "Notifications", "Уведомления"))

            VStack(spacing: 0) {
                ForEach(Array(NotificationKind.allCases.enumerated()), id: \.element) { index, kind in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: kind.symbol)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textTertiary)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(kind.title)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(kind.explanation)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        if kind.isMandatory {
                            Text(L10n.t("visada", "always", "всегда"))
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Theme.textTertiary)
                        } else {
                            Toggle("", isOn: Binding(
                                get: { !store.settings.isMuted(kind) },
                                set: { store.setNotificationKind(kind, enabled: $0) }
                            ))
                            .labelsHidden()
                            .tint(Theme.accent)
                        }
                    }
                    .padding(.vertical, 9)
                    if index < NotificationKind.allCases.count - 1 {
                        Divider().background(Theme.divider)
                    }
                }
            }
        }
        .brandCard()
    }

    // MARK: - Language

    private var languageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Sąsajos kalba", "Interface language", "Язык интерфейса"))

            HStack(spacing: 8) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Button {
                        store.setLanguage(language)
                        UISelectionFeedbackGenerator().selectionChanged()
                    } label: {
                        Text(language.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(store.settings.language == language ? .white : Theme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(
                                store.settings.language == language ? Theme.accent : Theme.surfaceElevated,
                                in: .rect(cornerRadius: Theme.controlRadius)
                            )
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
        .brandCard(padding: 16)
    }

    // MARK: - Compliance

    private var complianceCard: some View {
        NavigationLink {
            ComplianceView()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 17))
                    .foregroundStyle(store.overdueDataRequests.isEmpty ? Theme.textSecondary : Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("Atitiktis ir prašymai", "Compliance and requests", "Соответствие и обращения"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(complianceSubtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .brandCard(padding: 12)
        }
        .buttonStyle(.pressable)
    }

    private var complianceSubtitle: String {
        let open = store.openDataRequests.count
        if store.overdueDataRequests.count > 0 {
            return L10n.t(
                "Pavėluotų prašymų: \(store.overdueDataRequests.count)", "\(store.overdueDataRequests.count) requests overdue", "\(store.overdueDataRequests.count) обращений просрочено"
            )
        }
        if open > 0 {
            return L10n.t("Vykdomų prašymų: \(open)", "\(open) requests in progress", "\(open) обращений в работе")
        }
        return L10n.t("Sutikimai, saugojimo terminai, priklausomybės", "Consents, retention, dependencies", "Согласия, сроки хранения, зависимости")
    }

    // MARK: - Legal documents

    private var documentsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Dokumentai", "Documents", "Документы"))

            VStack(spacing: 0) {
                documentLink(document: .privacy) { isShowingPolicy = true }
                Divider().background(Theme.divider)
                documentLink(document: .terms) { isShowingTerms = true }
            }
        }
        .brandCard()
    }

    private func documentLink(document: LegalDocument, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: document.symbol)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textTertiary)
                    .frame(width: 22)
                Text(document.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(.vertical, 11)
        }
        .buttonStyle(.pressable)
    }

    // MARK: - Journal

    private var journalCard: some View {
        NavigationLink {
            AuditJournalView()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "list.bullet.rectangle.portrait")
                    .font(.system(size: 17))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(L10n.t("\(store.auditEvents.count) įrašų · saugoma \(store.settings.auditRetentionDays) d.", "\(store.auditEvents.count) records · kept for \(store.settings.auditRetentionDays) days", "\(store.auditEvents.count) записей · хранится \(store.settings.auditRetentionDays) дней"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .brandCard(padding: 12)
        }
        .buttonStyle(.pressable)
    }

    // MARK: - Data requests

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Duomenys", "Data", "Данные"))

            if store.can(.dataExport) {
                Button {
                    do {
                        let json = try store.exportJSON()
                        errorMessage = nil
                        exportPayload = ExportPayload(
                            title: L10n.t("Studijos duomenų bazės eksportas", "Studio database export", "Выгрузка базы студии"),
                            fileName: "unique-ops-export.json",
                            text: json
                        )
                    } catch {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            errorMessage = error.localizedDescription
                        }
                    }
                } label: {
                    actionRow(
                        symbol: "square.and.arrow.up",
                        title: L10n.t("Eksportuoti visus duomenis", "Export all data", "Выгрузить все данные"),
                        subtitle: L10n.t("JSON: klientai, užsakymai, mokėjimai, žurnalas", "JSON: clients, orders, payments, journal", "JSON: клиенты, заказы, платежи, журнал"),
                        tint: Theme.textPrimary
                    )
                }
                .buttonStyle(.pressable)

                Divider().background(Theme.divider)
            }

            Button {
                isConfirmingDelete = true
            } label: {
                actionRow(
                    symbol: "person.crop.circle.badge.minus",
                    title: L10n.t("Ištrinti paskyrą", "Delete account", "Удалить аккаунт"),
                    subtitle: L10n.t(
                        "Prisijungimas, slaptažodis ir sutikimai bus ištrinti visam laikui", "Sign-in, password and consents are deleted permanently", "Вход, пароль и согласия будут удалены навсегда"
                    ),
                    tint: Theme.accent
                )
            }
            .buttonStyle(.pressable)
        }
        .brandCard()
    }

    private func actionRow(symbol: String, title: String, subtitle: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundStyle(tint)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer()
        }
        .padding(.vertical, 8)
    }
}

// MARK: - Export preview

nonisolated struct ExportPayload: Identifiable, Sendable {
    var id: String { fileName }
    let title: String
    let fileName: String
    let text: String
}

/// Shows what is about to leave the app and offers the system share sheet.
struct ExportPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss

    let payload: ExportPayload

    private var sizeText: String {
        let bytes = payload.text.utf8.count
        if bytes < 1024 { return L10n.t("\(bytes) B", "\(bytes) B", "\(bytes) Б") }
        return String(format: L10n.t("%.1f KB", "%.1f KB", "%.1f КБ"), Double(bytes) / 1024)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(payload.title)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(Theme.textPrimary)
                            AccentRule(width: 30)
                            Text("\(payload.fileName) · \(sizeText)")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .brandCard(padding: 16)

                        Text(String(payload.text.prefix(6_000)))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .brandCard(padding: 12)
                    }
                    .padding(Theme.gutter)
                    // The share bar below is a safe-area inset and already reserves
                    // its own height; the extra 100 only added a dead band.
                    .padding(.bottom, 8)
                }
                .safeAreaInset(edge: .bottom) {
                    ShareLink(item: payload.text) {
                        HStack(spacing: 9) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 16, weight: .semibold))
                            Text(L10n.t("Bendrinti failą", "Share file", "Поделиться файлом"))
                                .font(.system(size: 17, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Theme.accent, in: .rect(cornerRadius: 27))
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Eksportas", "Export", "Выгрузка"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Uždaryti", "Close", "Закрыть")) { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
        .presentationContentInteraction(.scrolls)
    }
}
