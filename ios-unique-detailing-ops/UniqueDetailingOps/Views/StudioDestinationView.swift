import SwiftUI
import UniformTypeIdentifiers

/// Routes a catalogue entry to its screen. Permission is re-checked here, not
/// just when the row is drawn: hiding a button is presentation, refusing to
/// open the screen is the actual rule.
struct StudioDestinationView: View {
    @Environment(AppStore.self) private var store
    let destination: StudioDestination

    var body: some View {
        Group {
            if let permission = requiredPermission, !store.can(permission) {
                NoAccessView()
            } else {
                content
            }
        }
    }

    private var requiredPermission: Permission? {
        StudioCatalog.all.first { $0.destination == destination }?.permission
    }

    @ViewBuilder
    private var content: some View {
        switch destination {
        case .inventory: InventoryView()
        case .zones: ZonesView()
        case .offers: OffersView()
        case .onlineBooking: OnlineBookingView()
        case .giftCards: GiftCardsView()
        case .priceList: ServiceCatalogView()
        case .requisites: StudioRequisitesView()
        case .reports: ReportsView()
        case .finance: FinanceView()
        case .team: StaffManagementView()
        case .permissions: PermissionMatrixView()
        case .security: SecurityView()
        case .sessions: SessionsView()
        case .notifications: NotificationSettingsView()
        case .audit: AuditJournalView()
        case .compliance: ComplianceView()
        case .dataRequests: DataRequestsView()
        case .integrations: IntegrationsView()
        case .systemHealth: SystemHealthView()
        case .appearance: AppearanceView()
        case .account: ProfileView()
        case .support: SupportView()
        case .sync: SyncView()
        }
    }
}

/// Shown instead of the screen when the role may not open it. The person is
/// told plainly, rather than being shown an empty page.
struct NoAccessView: View {
    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            EmptyStateView(
                systemImage: "lock.fill",
                title: L10n.t("Nėra prieigos", "No access", "Нет доступа"),
                message: L10n.t(
                    "Jūsų rolė neturi teisių į šią skiltį. Kreipkitės į studijos vadovą.", "Your role has no rights to this section. Ask the studio manager.", "У вашей роли нет прав на этот раздел. Обратитесь к руководителю студии."
                )
            )
        }
        .navigationTitle(L10n.t("Skiltis uždaryta", "Section locked", "Раздел закрыт"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}

// MARK: - Shared scaffolding

/// Standard page chrome so every control-centre screen looks identical.
private struct StudioPage<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                content()
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 10)
            .padding(.bottom, 32)
            .scrollPageWidth(720)
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}

/// A short explanatory line under a section title. Used to state limits
/// honestly instead of letting a screen imply more than the app does.
private struct NoteText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.app(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Studio requisites

/// The studio's own identity: what prints on invoices and who the data-protection
/// operator is. These are facts only the owner knows, so the app asks rather than
/// ships them hard-coded.
///
/// Deliberately absent: any field for a provider API key. A secret compiled into
/// an app can be extracted from the binary by anyone who downloads it, so keys
/// belong on a server — never here.
struct StudioRequisitesView: View {
    @Environment(AppStore.self) private var store

    @State private var displayName: String = ""
    @State private var tagline: String = ""
    @State private var legalName: String = ""
    @State private var inn: String = ""
    @State private var ogrn: String = ""
    @State private var legalAddress: String = ""
    @State private var phone: String = ""
    @State private var email: String = ""
    @State private var website: String = ""
    @State private var errorMessage: String?
    @State private var didSave: Bool = false

    var body: some View {
        StudioPage(title: L10n.t("Studijos rekvizitai", "Studio details", "Реквизиты студии")) {
            if let errorMessage {
                InlineErrorBanner(message: errorMessage)
            }
            if didSave {
                SuccessBanner(message: L10n.t("Rekvizitai išsaugoti", "Details saved", "Реквизиты сохранены"))
            }

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Pavadinimas", "Name", "Название"))
                NoteText(text: L10n.t(
                    "Tai sąskaitos ir atliktų darbų akto antraštė.", "This is the header of the invoice and the work act.", "Это шапка счёта и акта выполненных работ."
                ))
                LabeledTextField(
                    title: L10n.t("Studijos pavadinimas", "Studio name", "Название студии"),
                    placeholder: "UNIQUE Detailing",
                    text: $displayName
                )
                LabeledTextField(
                    title: L10n.t("Eilutė po pavadinimu", "Line under the name", "Строка под названием"),
                    placeholder: L10n.t("Tavo automobilio estetikos centras", "Your car's aesthetics centre", "Центр эстетики вашего автомобиля"),
                    text: $tagline
                )
            }
            .brandCard()

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Juridiniai duomenys", "Legal entity or sole trader", "Юридические данные"))
                NoteText(text: L10n.t(
                    "Spausdinami dokumentų apačioje ir nurodo duomenų valdytoją studijos politikoje. Kol laukeliai tušti, dokumentuose jų tiesiog nėra — brūkšnelių nespausdiname.", "Printed at the bottom of documents and naming the data controller in the studio policy. While empty, documents simply omit them.", "Печатаются внизу документов и называют контролёра персональных данных в политике студии. Пока поля пусты, в документах их просто нет — прочерков не печатаем."
                ))
                LabeledTextField(
                    title: L10n.t("Juridinis asmuo arba individuali veikla", "Legal entity or sole trader", "Юрлицо или ИП"),
                    placeholder: L10n.t("UAB „Unique Motorworks“ / IV Vardenis Pavardenis", "Company or sole trader", "ЗАО «Unique Motorworks» / ИД Имя Фамилия"),
                    text: $legalName
                )
                LabeledTextField(title: L10n.t("Įmonės kodas", "Company code", "Код предприятия"), placeholder: "305123456", text: $inn)
                LabeledTextField(title: L10n.t("PVM mokėtojo kodas", "VAT number", "Код плательщика НДС"), placeholder: "LT100012345678", text: $ogrn)
                LabeledTextField(
                    title: L10n.t("Juridinis adresas", "Legal address", "Юридический адрес"),
                    placeholder: "Priestočio g. 9, Klaipėda",
                    text: $legalAddress
                )
            }
            .brandCard()

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Kontaktai", "Contacts", "Контакты"))
                NoteText(text: L10n.t(
                    "Pagalbos el. paštas reikalingas App Store / Google Play ir klientų prašymams dėl duomenų.", "A support address is required by the App Store / Google Play and for client data requests.", "Почта поддержки нужна для App Store / Google Play и для обращений клиентов по данным."
                ))
                LabeledTextField(
                    title: L10n.t("Studijos telefonas", "Studio phone", "Телефон студии"),
                    placeholder: "+370 616 72999",
                    text: $phone
                )
                LabeledTextField(
                    title: L10n.t("Pagalbos el. paštas", "Support email", "Почта поддержки"),
                    placeholder: "labas@uniquemotorworks.lt",
                    text: $email,
                    isEmail: true
                )
                LabeledTextField(
                    title: L10n.t("Svetainė", "Website", "Сайт"),
                    placeholder: "uniquemotorworks.lt",
                    text: $website
                )
            }
            .brandCard()

            releaseChecklist

            PrimaryActionButton(
                title: L10n.t("Išsaugoti", "Save", "Сохранить"),
                systemImage: "checkmark"
            ) {
                save()
            }
        }
        .onAppear(perform: load)
    }

    /// Shows exactly what is still missing for the App Store and the data
    /// documents. Absent when nothing is missing — a checklist of ticks is noise.
    @ViewBuilder
    private var releaseChecklist: some View {
        let missing = store.studioProfile.missingForRelease
        if !missing.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Ko trūksta išleidimui", "Missing for release", "Чего не хватает для релиза"))
                NoteText(text: L10n.t(
                    "Šių duomenų bus paprašyta teikiant programėlę į App Store / Google Play ir rengiant privatumo politiką.", "These are requested during App Store / Google Play submission and when preparing the privacy policy.", "Эти данные спросят при подаче в App Store / Google Play и при подготовке политики конфиденциальности."
                ))
                ForEach(missing, id: \.self) { item in
                    InfoRow(symbol: "minus.circle", title: item, value: "—")
                }
            }
            .brandCard()
        }
    }

    private func load() {
        let profile = store.studioProfile
        displayName = profile.displayName
        tagline = profile.tagline
        legalName = profile.legalName
        inn = profile.inn
        ogrn = profile.ogrn
        legalAddress = profile.legalAddress
        phone = profile.phone
        email = profile.email
        website = profile.website
    }

    private func save() {
        errorMessage = nil
        didSave = false
        do {
            // The name prints on every document, so it may not be blank; the
            // rest are optional until the studio has them.
            let name = try Validator.text(
                displayName,
                field: L10n.t("Studijos pavadinimas", "Studio name", "Название студии")
            )
            let cleanEmail = try Validator.email(email, required: false)
            let cleanPhone = try Validator.phone(phone, required: false)

            let profile = StudioProfile(
                displayName: name,
                tagline: tagline.trimmingCharacters(in: .whitespacesAndNewlines),
                legalName: legalName.trimmingCharacters(in: .whitespacesAndNewlines),
                inn: inn.trimmingCharacters(in: .whitespacesAndNewlines),
                ogrn: ogrn.trimmingCharacters(in: .whitespacesAndNewlines),
                legalAddress: legalAddress.trimmingCharacters(in: .whitespacesAndNewlines),
                phone: cleanPhone,
                email: cleanEmail,
                website: website.trimmingCharacters(in: .whitespacesAndNewlines)
            )

            guard store.updateStudioProfile(profile) else {
                errorMessage = L10n.t(
                    "Rekvizitus keisti gali tik vadovas.", "Only a manager may change the studio details.", "Изменять реквизиты может только руководитель."
                )
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                return
            }

            load()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { didSave = true }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            errorMessage = error.localizedDescription
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

// MARK: - Appearance

/// Theme, language and accessibility. Changing the theme applies instantly —
/// the whole app reads one semantic palette, so nothing is inverted by hand.
struct AppearanceView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        StudioPage(title: L10n.t("Išvaizda", "Appearance", "Оформление")) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Tema", "Theme", "Тема"))
                NoteText(text: L10n.t(
                    "„Sistemos“ seka įrenginio jungiklį ir keičiasi iš karto, be paleidimo iš naujo.", "“System” follows the device switch and changes instantly, with no relaunch.", "«Системная» следует переключателю устройства и меняется сразу, без перезапуска."
                ))

                HStack(spacing: 8) {
                    ForEach(AppAppearance.allCases, id: \.self) { option in
                        Button {
                            store.setAppearance(option)
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            VStack(spacing: 7) {
                                Image(systemName: option.symbol)
                                    .font(.app(size: 17))
                                Text(option.title)
                                    .font(.app(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(store.settings.appearance == option ? .white : Theme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 72)
                            .background(
                                store.settings.appearance == option ? Theme.accent : Theme.surfaceElevated,
                                in: .rect(cornerRadius: Theme.controlRadius)
                            )
                        }
                        .buttonStyle(.pressable)
                        .accessibilityAddTraits(store.settings.appearance == option ? [.isSelected, .isButton] : .isButton)
                    }
                }
            }
            .brandCard()

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Sąsajos kalba", "Interface language", "Язык интерфейса"))
                HStack(spacing: 8) {
                    ForEach(AppLanguage.allCases, id: \.self) { language in
                        Button {
                            store.setLanguage(language)
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            Text(language.title)
                                .font(.app(size: 14, weight: .semibold))
                                .foregroundStyle(store.settings.language == language ? .white : Theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(
                                    store.settings.language == language ? Theme.accent : Theme.surfaceElevated,
                                    in: .rect(cornerRadius: Theme.controlRadius)
                                )
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
            .brandCard()

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Prieinamumas", "Accessibility", "Доступность"))
                NoteText(text: L10n.t(
                    "Teksto dydis, VoiceOver ir mažesnis judėjimas imami iš įrenginio nustatymų — programėlė jų laikosi automatiškai.", "Text size, screen reader and reduced motion come from the device settings — the app follows them automatically.", "Размер текста, экранный диктор и уменьшение движения берутся из настроек устройства — приложение следует им автоматически."
                ))
                InfoRow(symbol: "textformat.size", title: L10n.t("Teksto dydis", "Text size", "Размер текста"), value: L10n.t("Sistemos", "System", "Системный"))
                InfoRow(symbol: "speaker.wave.2", title: "VoiceOver", value: L10n.t("Palaikoma", "Supported", "Поддерживается"))
                InfoRow(symbol: "figure.walk.motion", title: L10n.t("Mažiau judesio", "Reduce motion", "Меньше движения"), value: L10n.t("Sistemos", "System", "Системное"))
            }
            .brandCard()
        }
    }
}

// MARK: - Sessions

/// Every sign-in of this account, with a way to end any of them.
struct SessionsView: View {
    @Environment(AppStore.self) private var store
    @State private var revokeCandidate: SessionRecord?

    var body: some View {
        StudioPage(title: L10n.t("Aktyvios sesijos", "Active sessions", "Активные сессии")) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(
                    title: L10n.t("Prisijungimai", "Sign-ins", "Входы"),
                    trailing: L10n.t(
                        "Aktyvių: \(store.accountSessions.filter(\.isActive).count)", "\(store.accountSessions.filter(\.isActive).count) active", "\(store.accountSessions.filter(\.isActive).count) активных"
                    )
                )
                NoteText(text: L10n.t(
                    "Sesija galioja 12 valandų, uždaroma po 30 minučių neveiklumo ir atnaujinama kas 15 darbo minučių.", "A session lives 12 hours, closes after 30 idle minutes and rotates every 15 minutes of use.", "Сессия живёт 12 часов, закрывается после 30 минут бездействия и продлевается каждые 15 минут работы."
                ))

                if store.accountSessions.isEmpty {
                    Text(L10n.t("Prisijungimų įrašų nėra.", "No sign-in records.", "Записей о входах нет."))
                        .font(.app(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(store.accountSessions.enumerated()), id: \.element.id) { index, session in
                            row(session)
                            if index < store.accountSessions.count - 1 {
                                Divider().background(Theme.divider)
                            }
                        }
                    }
                }
            }
            .brandCard()
        }
        .confirmationDialog(
            L10n.t("Baigti šį prisijungimą?", "End this session?", "Завершить этот вход?"),
            isPresented: Binding(get: { revokeCandidate != nil }, set: { if !$0 { revokeCandidate = nil } }),
            titleVisibility: .visible
        ) {
            Button(L10n.t("Baigti", "End", "Завершить"), role: .destructive) {
                if let session = revokeCandidate {
                    store.revokeSession(id: session.id)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
                revokeCandidate = nil
            }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) { revokeCandidate = nil }
        } message: {
            Text(L10n.t(
                "Įrenginiui teks prisijungti iš naujo.", "That device will have to sign in again.", "Устройству придётся войти заново."
            ))
        }
    }

    private func row(_ session: SessionRecord) -> some View {
        let isCurrent = session.id == store.currentSessionID

        return HStack(spacing: 12) {
            Image(systemName: session.platform == "iOS" ? "iphone" : "desktopcomputer")
                .font(.app(size: 15))
                .foregroundStyle(session.isActive ? Theme.textPrimary : Theme.textTertiary)
                .frame(width: 34, height: 34)
                .background(Theme.surfaceElevated, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(session.deviceName)
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    if isCurrent {
                        Text(L10n.t("šis įrenginys", "this device", "это устройство"))
                            .font(.app(size: 10, weight: .bold))
                            .foregroundStyle(Theme.success)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.success.opacity(0.15), in: Capsule())
                    }
                }
                Text(session.isActive
                     ? L10n.t("Aktyvumas: \(Formatters.historyDate(session.lastActiveAt))", "Active: \(Formatters.historyDate(session.lastActiveAt))", "Активность: \(Formatters.historyDate(session.lastActiveAt))")
                     : (session.endReason?.title ?? L10n.t("Baigta", "Ended", "Завершена")))
                    .font(.app(size: 11))
                    .foregroundStyle(Theme.textTertiary)
                Text("\(session.platform) · \(session.appVersion)")
                    .font(.app(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }

            Spacer(minLength: 6)

            if session.isActive {
                Button {
                    revokeCandidate = session
                } label: {
                    Text(L10n.t("Baigti", "End", "Завершить"))
                        .font(.app(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(.vertical, 9)
    }
}

// MARK: - Notifications

/// Which categories reach the person, and through which channel.
struct NotificationSettingsView: View {
    @Environment(AppStore.self) private var store
    @State private var isRequestingPush: Bool = false
    @State private var pushDenied: Bool = false

    var body: some View {
        StudioPage(title: L10n.t("Pranešimai", "Notifications", "Уведомления")) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Pristatymo būdas", "Delivery channel", "Способ доставки"))
                NoteText(text: L10n.t(
                    "Programėlės viduje pranešimai rodomi visada. Sistemos pranešimai kuriami pačiame įrenginyje — joks žetonas niekur nesiunčiamas.", "In-app alerts always work. System alerts are produced on the device itself — no token is sent anywhere.", "Приложение показывает уведомления внутри себя всегда. Системные уведомления iOS создаются на самом устройстве — ни один токен никуда не отправляется."
                ))

                if pushDenied {
                    InlineErrorBanner(message: L10n.t(
                        "Sistema uždraudė šios programėlės pranešimus. Juos įjungti galima įrenginio nustatymuose.", "The system denied notifications for this app. Enable them in the device settings.", "Система запретила уведомления для приложения. Включить их можно в настройках устройства."
                    ))
                }

                Toggle(isOn: Binding(
                    get: { store.settings.isSystemPushEnabled },
                    set: { isOn in
                        if isOn {
                            isRequestingPush = true
                            Task {
                                let granted = await store.enableSystemPush()
                                pushDenied = !granted
                                isRequestingPush = false
                            }
                        } else {
                            store.disableSystemPush()
                            pushDenied = false
                        }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L10n.t("Sistemos pranešimai", "System notifications", "Системные уведомления"))
                            .font(.app(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(L10n.t("Įspėjimai, kai programėlė uždaryta.", "Alerts while the app is closed.", "Оповещения, когда приложение закрыто."))
                            .font(.app(size: 11))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .tint(Theme.accent)
                .disabled(isRequestingPush)
            }
            .brandCard()

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Kategorijos", "Categories", "Категории"))
                VStack(spacing: 0) {
                    ForEach(Array(NotificationKind.allCases.enumerated()), id: \.element) { index, kind in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: kind.symbol)
                                .font(.app(size: 13))
                                .foregroundStyle(Theme.textTertiary)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(kind.title)
                                    .font(.app(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(kind.explanation)
                                    .font(.app(size: 11))
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 8)
                            if kind.isMandatory {
                                Text(L10n.t("visada", "always", "всегда"))
                                    .font(.app(size: 10, weight: .bold))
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
    }
}

// MARK: - Permission matrix

/// Who may do what, read from the same `Permission` table the app enforces —
/// this screen cannot drift from the real rules because it has no copy of them.
struct PermissionMatrixView: View {
    var body: some View {
        StudioPage(title: L10n.t("Rolių teisės", "Role permissions", "Права ролей")) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Prieigos matrica", "Access matrix", "Матрица доступа"))
                NoteText(text: L10n.t(
                    "Tai ne taisyklių kopija, o tos pačios teisės, kurias tikrina programėlė. Rolės suteikiamos mažiausių privilegijų principu.", "Not a copy of the rules — these are the rights the app checks. Roles follow least privilege.", "Это не копия правил, а те самые права, которые проверяет приложение. Роли выдаются по принципу минимальных привилегий."
                ))

                HStack(spacing: 0) {
                    Text("")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(StaffRole.allCases.sorted { $0.sortOrder < $1.sortOrder }, id: \.self) { role in
                        Text(role.title)
                            .font(.app(size: 10, weight: .bold))
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(width: 62)
                    }
                }
            }
            .brandCard()

            ForEach(permissionGroups, id: \.title) { group in
                VStack(alignment: .leading, spacing: 10) {
                    Text(group.title.uppercased())
                        .font(.app(size: 11, weight: .bold))
                        .foregroundStyle(Theme.textTertiary)
                        .tracking(0.6)

                    VStack(spacing: 0) {
                        ForEach(Array(group.permissions.enumerated()), id: \.element) { index, permission in
                            HStack(spacing: 0) {
                                Text(permission.title)
                                    .font(.app(size: 13))
                                    .foregroundStyle(Theme.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .fixedSize(horizontal: false, vertical: true)

                                ForEach(StaffRole.allCases.sorted { $0.sortOrder < $1.sortOrder }, id: \.self) { role in
                                    Image(systemName: role.can(permission) ? "checkmark.circle.fill" : "minus")
                                        .font(.app(size: 13))
                                        .foregroundStyle(role.can(permission) ? Theme.success : Theme.textTertiary)
                                        .frame(width: 62)
                                        .accessibilityLabel(
                                            role.can(permission)
                                                ? L10n.t("\(role.title): leidžiama", "\(role.title): allowed", "\(role.title): разрешено")
                                                : L10n.t("\(role.title): nėra prieigos", "\(role.title): no access", "\(role.title): нет доступа")
                                        )
                                }
                            }
                            .padding(.vertical, 9)

                            if index < group.permissions.count - 1 {
                                Divider().background(Theme.divider)
                            }
                        }
                    }
                }
                .brandCard()
            }
        }
    }

    private struct PermissionGroup {
        let title: String
        let permissions: [Permission]
    }

    private var permissionGroups: [PermissionGroup] {
        [
            PermissionGroup(title: L10n.t("Užsakymai", "Orders", "Заказы"), permissions: [
                .ordersRead, .ordersCreate, .ordersCheckIn, .ordersHandover, .ordersReopen, .ordersDelete,
            ]),
            PermissionGroup(title: L10n.t("Klientai", "Clients", "Клиенты"), permissions: [
                .clientsRead, .clientsCreate, .clientsUpdate,
            ]),
            PermissionGroup(title: L10n.t("Pinigai", "Money", "Деньги"), permissions: [
                .paymentsRead, .paymentsCreate, .paymentsRefund, .invoicesIssue, .pricesRead, .pricesEdit, .reportsRead,
            ]),
            PermissionGroup(title: L10n.t("Sandėlis ir komanda", "Warehouse and team", "Склад и команда"), permissions: [
                .inventoryRead, .inventoryManage, .teamRead, .staffManage,
            ]),
            PermissionGroup(title: L10n.t("Duomenys ir saugumas", "Data and security", "Данные и безопасность"), permissions: [
                .auditRead, .dataExport, .dataPurge, .complianceRead, .dataRequestsManage,
            ]),
        ]
    }
}

// MARK: - Finance

/// Money that actually moved: every payment and refund the studio recorded.
struct FinanceView: View {
    @Environment(AppStore.self) private var store

    private var recent: [Payment] {
        store.payments.sorted { $0.date > $1.date }
    }

    var body: some View {
        StudioPage(title: L10n.t("Mokėjimai ir grąžinimai", "Payments and refunds", "Оплаты и возвраты")) {
            // The front desk closes the drawer here (Reports are manager-only).
            CashUpCard()

            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: L10n.t("Suvestinė", "Totals", "Итоги"))
                HStack(spacing: 0) {
                    StatBlock(
                        caption: L10n.t("Mėnesio pajamos", "Revenue this month", "Выручка за месяц"),
                        value: Formatters.money(store.revenueThisMonth),
                        tint: Theme.accent
                    )
                    Rectangle().fill(Theme.divider).frame(width: 1, height: 34).padding(.horizontal, 12)
                    StatBlock(
                        caption: L10n.t("Klientų skola", "Client debt", "Долг клиентов"),
                        value: Formatters.money(store.totalDebt),
                        tint: store.totalDebt > 0 ? Theme.warning : Theme.textPrimary
                    )
                }
            }
            .brandCard(padding: 16)

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Kaip priimami pinigai", "How money is taken", "Как принимаются деньги"))
                NoteText(text: L10n.t(
                    "Mokėjimas fiksuojamas studijos kasoje: programėlė užrašo faktą, o ne atlieka mokėjimą. Kortelių duomenys nesaugomi ir neperduodami.", "Payment is taken at the studio desk: the app records the fact, it does not process the charge. No card data is stored or transmitted.", "Оплата фиксируется на кассе студии: приложение записывает факт, а не проводит платёж. Данные карт не хранятся и не передаются."
                ))
                InfoRow(symbol: "creditcard", title: L10n.t("Tiekėjas", "Provider", "Провайдер"), value: store.paymentProvider.displayName)
                InfoRow(
                    symbol: "arrow.uturn.backward",
                    title: L10n.t("Grąžinimai", "Refunds", "Возвраты"),
                    value: store.paymentProvider.supportsRefund ? L10n.t("Palaikomi", "Supported", "Поддерживаются") : L10n.t("Ne", "No", "Нет")
                )
                InfoRow(
                    symbol: "shield.lefthalf.filled",
                    title: L10n.t("Apsauga nuo dvigubo nuskaitymo", "Double-charge protection", "Защита от двойного списания"),
                    value: L10n.t("Idempotencijos raktas", "Idempotency key", "Ключ идемпотентности")
                )
            }
            .brandCard()

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(
                    title: L10n.t("Operacijų istorija", "Transaction history", "История операций"),
                    trailing: recent.isEmpty ? nil : "\(recent.count)"
                )

                if recent.isEmpty {
                    Text(L10n.t("Operacijų dar nebuvo.", "No transactions yet.", "Операций пока не было."))
                        .font(.app(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.vertical, 4)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(recent.prefix(40).enumerated()), id: \.element.id) { index, payment in
                            paymentRow(payment)
                            if index < min(recent.count, 40) - 1 {
                                Divider().background(Theme.divider)
                            }
                        }
                    }
                    if recent.count > 40 {
                        NoteText(text: L10n.t(
                            "Rodomos paskutinės 40 operacijų. Visa istorija — duomenų eksporte.", "Showing the latest 40. The full history is in the data export.", "Показаны последние 40 операций. Полная история — в выгрузке данных."
                        ))
                    }
                }
            }
            .brandCard()
        }
    }

    private func paymentRow(_ payment: Payment) -> some View {
        let job = store.job(id: payment.jobID)

        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: payment.isRefund ? "arrow.uturn.backward.circle" : payment.method.symbol)
                .font(.app(size: 14))
                .foregroundStyle(payment.isRefund ? Theme.warning : Theme.textSecondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(job.map { "\($0.vehicle) · \($0.customerName)" } ?? L10n.t("Užsakymas pašalintas", "Order removed", "Заказ удалён"))
                    .font(.app(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text("\(payment.method.title) · \(Formatters.historyDate(payment.date))")
                    .font(.app(size: 11))
                    .foregroundStyle(Theme.textTertiary)
                if !payment.note.isEmpty {
                    Text(payment.note)
                        .font(.app(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 3) {
                Text(Formatters.money(payment.amount))
                    .font(.app(size: 14, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(payment.amount < 0 ? Theme.warning : Theme.textPrimary)
                Text(payment.status.title)
                    .font(.app(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.vertical, 9)
    }
}

// MARK: - Integrations

/// Every external service the app can talk to, with its real state. Anything
/// that is not connected says so — there are no placeholder "coming soon" rows.
struct IntegrationsView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        StudioPage(title: L10n.t("Integracijos", "Integrations", "Интеграции")) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Principas", "How this works", "Принцип"))
                NoteText(text: L10n.t(
                    "Kiekviena išorinė paslauga paslėpta už protokolo: tiekėją galima pakeisti neperrašant programėlės. Tiekėjų raktai niekada nesaugomi programėlėje — jų vieta studijos serveryje.", "Every external service sits behind a protocol: a provider can be replaced without rewriting the app. Provider keys never live in the app — they belong on the studio server.", "Каждый внешний сервис скрыт за протоколом: поставщика можно заменить, не переписывая приложение. Ключи провайдеров никогда не хранятся в приложении — им место на сервере студии."
                ))
            }
            .brandCard()

            providerCard(
                title: L10n.t("Mokėjimai", "Take payments", "Оплаты"),
                name: store.paymentProvider.displayName,
                state: .degraded,
                detail: L10n.t(
                    "Studijos kasa: mokėjimas registruojamas rankiniu būdu. Internetiniai mokėjimai (Paysera, Montonio, Stripe) prijungiami per tą patį protokolą.", "Studio cash desk: payment is recorded by hand. Online payments (Paysera, Montonio, Stripe) plug into this same protocol.", "Касса студии: оплата фиксируется вручную. Онлайн-платежи (Paysera, Montonio, Stripe) подключаются на этом же протоколе."
                ),
                symbol: "creditcard"
            )

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "SMS")
                NoteText(text: L10n.t(
                    "Šliuzai bandomi paeiliui: jei pirmasis nepasiekiamas, siuntimas perduodamas kitam.", "Gateways are tried in order: if the first is unreachable, the next one takes over.", "Шлюзы пробуются по очереди: если первый недоступен, отправка уходит следующему."
                ))
                VStack(spacing: 0) {
                    ForEach(Array(store.smsService.providers.enumerated()), id: \.offset) { index, provider in
                        HStack(spacing: 12) {
                            Image(systemName: provider.isReachable ? "checkmark.circle.fill" : "minus.circle")
                                .font(.app(size: 14))
                                .foregroundStyle(provider.isReachable ? Theme.success : Theme.textTertiary)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(provider.displayName)
                                    .font(.app(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(provider.jurisdiction)
                                    .font(.app(size: 11))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            Spacer(minLength: 6)
                            Text(provider.isReachable
                                 ? L10n.t("Aktyvus", "Active", "Активен")
                                 : L10n.t("Neprijungtas", "Not configured", "Не подключён"))
                                .font(.app(size: 11, weight: .semibold))
                                .foregroundStyle(provider.isReachable ? Theme.success : Theme.textTertiary)
                        }
                        .padding(.vertical, 9)

                        if index < store.smsService.providers.count - 1 {
                            Divider().background(Theme.divider)
                        }
                    }
                }
            }
            .brandCard()

            providerCard(
                title: L10n.t("El. paštas", "Email", "Почта"),
                name: store.mailTransport.displayName,
                state: .degraded,
                detail: L10n.t(
                    "Sąskaitos siunčiamos per įrenginio pašto programą. Nuosavas pašto serveris neprijungtas, todėl pristatymas nesekamas.", "Invoices go through the device mail client. No mail server is connected, so delivery is not tracked.", "Счета уходят через почтовый клиент устройства. Свой почтовый сервер не подключён, поэтому доставка не отслеживается."
                ),
                symbol: "envelope"
            )

            providerCard(
                title: L10n.t("Pranešimai", "Notifications", "Уведомления"),
                name: store.pushService.displayName,
                state: store.settings.isSystemPushEnabled ? .operational : .notConfigured,
                detail: L10n.t(
                    "Pranešimus kuria pats įrenginys. Žetonas neregistruojamas, niekas nesiunčiama į išorę.", "Alerts are produced by the device itself. No token is registered, nothing leaves the app.", "Уведомления создаёт само устройство. Токен не регистрируется, ничего не отправляется наружу."
                ),
                symbol: "bell"
            )

            providerCard(
                title: L10n.t("Saugykla", "Storage", "Хранилище"),
                name: store.backend.displayName,
                state: store.backend.isRemote ? .operational : .degraded,
                detail: store.backend.dataResidency,
                symbol: "internaldrive"
            )

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Ko čia nėra", "What is absent", "Чего здесь нет"))
                NoteText(text: L10n.t(
                    "Pokalbių programos, analitika, reklamos sekikliai ir trečiųjų šalių SDK programėlėje nenaudojami. Klientų duomenys keliauja tik į studijos sinchronizavimo serverį, jei jis įjungtas.", "Messengers, analytics, ad trackers and third-party SDKs are not used. Client data travels only to the studio's own sync server, when turned on.", "Мессенджеры, аналитика, рекламные трекеры и сторонние SDK в приложении не используются. Данные клиентов передаются только на сервер синхронизации студии, если он включён."
                ))
            }
            .brandCard()
        }
    }

    private func providerCard(
        title: String,
        name: String,
        state: ComponentState,
        detail: String,
        symbol: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.app(size: 15))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.app(size: 15, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(name)
                        .font(.app(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                StateBadge(state: state)
            }
            NoteText(text: detail)
        }
        .brandCard()
    }
}

/// Honest state pill used by the integration and health screens.
struct StateBadge: View {
    let state: ComponentState

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: state.symbol)
                .font(.app(size: 10, weight: .bold))
            Text(state.title)
                .font(.app(size: 11, weight: .semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tint.opacity(0.14), in: Capsule())
    }

    private var tint: Color {
        switch state {
        case .operational: return Theme.success
        case .degraded: return Theme.warning
        case .unavailable: return Theme.accent
        case .notConfigured: return Theme.textSecondary
        }
    }
}

// MARK: - System health

/// Components, diagnostics and the backup story — stated plainly, including
/// the parts the studio does not have.
struct SystemHealthView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL

    @State private var document: ShareableDocument?
    @State private var isImportingBackup: Bool = false
    /// Verified backup awaiting the person's confirmation before it overwrites.
    @State private var pendingRestore: StudioBackup?
    @State private var backupError: String?
    @State private var restoreSummary: String?

    var body: some View {
        StudioPage(title: L10n.t("Sistemos būklė", "System health", "Состояние системы")) {
            if let backupError {
                InlineErrorBanner(message: backupError)
            }
            if let restoreSummary {
                SuccessBanner(message: restoreSummary)
            }
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Komponentai", "Components", "Компоненты"))
                VStack(spacing: 0) {
                    ForEach(Array(store.systemComponents.enumerated()), id: \.element.id) { index, component in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 12) {
                                Image(systemName: component.symbol)
                                    .font(.app(size: 14))
                                    .foregroundStyle(Theme.textTertiary)
                                    .frame(width: 22)
                                Text(component.title)
                                    .font(.app(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer(minLength: 6)
                                StateBadge(state: component.state)
                            }
                            Text(component.detail)
                                .font(.app(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.leading, 34)
                            if let action = component.action {
                                componentActionButton(action)
                                    .padding(.leading, 34)
                                    .padding(.top, 4)
                            }
                        }
                        .padding(.vertical, 10)

                        if index < store.systemComponents.count - 1 {
                            Divider().background(Theme.divider)
                        }
                    }
                }
            }
            .brandCard()

            backupCard

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Diagnostika", "Diagnostics", "Диагностика"))
                NoteText(text: L10n.t(
                    "Čia tik saugi informacija: slaptažodžių, raktų ir žetonų diagnostikoje nėra.", "Safe information only: no passwords, keys or tokens appear here.", "Здесь только безопасные сведения: паролей, ключей и токенов в диагностике нет."
                ))
                InfoRow(symbol: "number", title: L10n.t("Versija", "Version", "Версия"), value: AppStore.appVersion)
                InfoRow(symbol: "shippingbox", title: L10n.t("Aplinka", "Environment", "Среда"), value: store.environment.title)
                InfoRow(symbol: "iphone", title: L10n.t("Platforma", "Platform", "Платформа"), value: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
                InfoRow(symbol: "doc.text", title: L10n.t("Dokumentų redakcija", "Policy version", "Редакция документов"), value: AppStore.policyVersion)
                InfoRow(symbol: "wifi.slash", title: L10n.t("Tinklo užklausos", "Network calls", "Сетевые вызовы"), value: L10n.t("Nėra", "None", "Отсутствуют"))
            }
            .brandCard()
        }
        .documentShare($document)
        .fileImporter(
            isPresented: $isImportingBackup,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
        .confirmationDialog(
            L10n.t("Atkurti duomenis iš kopijos?", "Restore data from this backup?", "Восстановить данные из копии?"),
            isPresented: Binding(
                get: { pendingRestore != nil },
                set: { if !$0 { pendingRestore = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(L10n.t("Pakeisti duomenis", "Replace data", "Заменить данные"), role: .destructive) {
                performRestore()
            }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) { pendingRestore = nil }
        } message: {
            Text(pendingRestore.map { backup in
                L10n.t(
                    "Kopija nuo \(Formatters.historyDate(backup.createdAt)).\n\(backup.summary)\n\nDabartiniai užsakymai, klientai ir mokėjimai bus pakeisti. Veiksmų žurnalas išliks visas.", "Backup from \(Formatters.historyDate(backup.createdAt)).\n\(backup.summary)\n\nCurrent orders, clients and payments will be replaced. The audit journal is kept in full.", "Копия от \(Formatters.historyDate(backup.createdAt)).\n\(backup.summary)\n\nТекущие заказы, клиенты и оплаты будут заменены. Журнал действий сохранится целиком."
                )
            } ?? "")
        }
    }

    // MARK: - Backup and restore

    /// A backup is only real if it can be restored, so the same card that makes
    /// one also takes one back — and states plainly what the file does and does
    /// not contain.
    @ViewBuilder
    private func componentActionButton(_ action: ComponentAction) -> some View {
        let label = HStack(spacing: 6) {
            Text(action.title)
                .font(.app(size: 13, weight: .semibold))
            Image(systemName: "chevron.right")
                .font(.app(size: 11, weight: .semibold))
        }
        .foregroundStyle(Theme.accent)
        .frame(minHeight: 44)
        .contentShape(.rect)

        switch action {
        case .connectSync:
            NavigationLink(value: StudioDestination.sync) { label }
                .buttonStyle(.plain)
        case .enableNotifications:
            Button {
                Task {
                    let granted = await store.enableSystemPush()
                    // Declined earlier at the OS level: only Settings can turn it on.
                    if !granted, let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            } label: { label }
                .buttonStyle(.plain)
        case .backupNow:
            Button {
                store.runAutomaticBackupIfDue(force: true)
            } label: { label }
                .buttonStyle(.plain)
        }
    }

    private var backupCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Atsarginės kopijos", "Backups", "Резервные копии"))

            NoteText(text: L10n.t(
                "Automatinių serverio kopijų nėra — studija kol kas neturi serverio. Kurkite kopiją rankiniu būdu kartą per savaitę ir laikykite ją „Failuose“ ar debesyje. Slaptažodžiai į kopiją nepatenka — po atkūrimo vadovas juos išduoda iš naujo.", "There are no automatic server backups — the studio has no server yet. Make one by hand every week and keep it in Files or your cloud. Passwords are never included: after a restore the manager issues them again.", "Автоматических серверных копий нет — сервера у студии пока нет. Создавайте копию вручную раз в неделю и храните её в «Файлах» или облаке. Пароли в копию не попадают — после восстановления руководитель выдаёт их заново."
            ))

            InfoRow(
                symbol: "externaldrive",
                title: L10n.t("Automatinės kopijos", "Automatic backups", "Автоматические копии"),
                value: L10n.t("Neprijungtos", "Not configured", "Не подключены"),
                tint: Theme.warning
            )
            InfoRow(
                symbol: "checkmark.shield",
                title: L10n.t("Tikrinama atkuriant", "Verified on restore", "Проверка при восстановлении"),
                value: L10n.t("Taip", "Yes", "Да"),
                tint: Theme.success
            )

            if store.can(.dataExport) {
                PrimaryActionButton(
                    title: L10n.t("Sukurti kopiją", "Create a backup", "Создать копию"),
                    systemImage: "arrow.down.doc"
                ) {
                    createBackup()
                }
            }

            if store.can(.dataPurge) {
                Button {
                    backupError = nil
                    isImportingBackup = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.up.doc")
                            .font(.app(size: 13, weight: .semibold))
                        Text(L10n.t("Atkurti iš kopijos", "Restore from a backup", "Восстановить из копии"))
                            .font(.app(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: 23))
                }
                .buttonStyle(.pressable)
            }
        }
        .brandCard()
    }

    private func createBackup() {
        do {
            document = ShareableDocument(url: try store.createBackup())
            withAnimation { backupError = nil }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            showBackupError(error)
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                // Verified first, applied only after the person confirms.
                pendingRestore = try store.inspectBackup(at: url)
                withAnimation { backupError = nil }
            } catch {
                showBackupError(error)
            }
        case .failure:
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                backupError = L10n.t(
                    "Nepavyko atidaryti failo. Bandykite dar kartą.", "The file could not be opened. Please try again.", "Не удалось открыть файл. Попробуйте ещё раз."
                )
            }
        }
    }

    private func performRestore() {
        guard let backup = pendingRestore else { return }
        pendingRestore = nil
        do {
            try store.restore(from: backup)
            withAnimation {
                backupError = nil
                restoreSummary = L10n.t(
                    "Duomenys atkurti: \(backup.summary)", "Data restored: \(backup.summary)", "Данные восстановлены: \(backup.summary)"
                )
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            showBackupError(error)
        }
    }

    private func showBackupError(_ error: Error) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            restoreSummary = nil
            backupError = error.localizedDescription
        }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

// MARK: - Support

/// Help, documents and a safe problem report.
struct SupportView: View {
    @Environment(AppStore.self) private var store
    @State private var isShowingPolicy: Bool = false
    @State private var isShowingTerms: Bool = false
    @State private var diagnosticID: String = ""

    var body: some View {
        StudioPage(title: L10n.t("Pagalba", "Support", "Поддержка")) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Dokumentai", "Documents", "Документы"))
                Button { isShowingPolicy = true } label: {
                    documentRow(
                        symbol: "hand.raised.fill",
                        title: L10n.t("Privatumo politika", "Privacy policy", "Политика обработки данных")
                    )
                }
                .buttonStyle(.pressable)
                Divider().background(Theme.divider)
                Button { isShowingTerms = true } label: {
                    documentRow(
                        symbol: "doc.plaintext.fill",
                        title: L10n.t("Naudojimo sąlygos", "Terms of use", "Условия использования")
                    )
                }
                .buttonStyle(.pressable)
            }
            .brandCard()

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Pranešti apie problemą", "Report a problem", "Сообщить о проблеме"))
                NoteText(text: L10n.t(
                    "Kreipimosi numeris padės išsiaiškinti situaciją. Jame nėra asmens duomenų, slaptažodžių ir raktų — tik kreipimosi momentas ir programėlės versija.", "A reference number helps investigate. It carries no personal data, passwords or keys — only the moment and the app version.", "Номер обращения поможет разобраться в ситуации. Он не содержит персональных данных, паролей и ключей — только момент обращения и версию приложения."
                ))

                if diagnosticID.isEmpty {
                    PrimaryActionButton(
                        title: L10n.t("Gauti kreipimosi numerį", "Get a reference number", "Получить номер обращения"),
                        systemImage: "lifepreserver"
                    ) {
                        diagnosticID = Self.makeDiagnosticID()
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(diagnosticID)
                            .font(.app(size: 18, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.textPrimary)
                            .textSelection(.enabled)
                        Text(L10n.t(
                            "Nurodykite šį numerį kreipdamiesi.", "Quote this number when you get in touch.", "Продиктуйте этот номер при обращении."
                        ))
                        .font(.app(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                }
            }
            .brandCard()

            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Apie programėlę", "About", "О приложении"))
                InfoRow(symbol: "number", title: L10n.t("Versija", "Version", "Версия"), value: AppStore.appVersion)
                InfoRow(symbol: "building.2", title: L10n.t("Studija", "Studio", "Студия"), value: "UNIQUE Detailing")
                InfoRow(symbol: "location", title: L10n.t("Duomenų saugojimas", "Data storage", "Хранение данных"), value: L10n.t("Studijos įrenginys", "Studio device", "Устройство студии"))
            }
            .brandCard()
        }
        .sheet(isPresented: $isShowingPolicy) { LegalDocumentSheet(document: .privacy) }
        .sheet(isPresented: $isShowingTerms) { LegalDocumentSheet(document: .terms) }
    }

    private func documentRow(symbol: String, title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.app(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 24)
            Text(title)
                .font(.app(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.app(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.vertical, 8)
    }

    /// A short opaque reference. Deliberately carries no account, device or
    /// personal identifier — only a timestamp and randomness.
    private static func makeDiagnosticID() -> String {
        let stamp = Int(Date().timeIntervalSince1970) % 1_000_000
        let random = Int.random(in: 100...999)
        return "UD-\(stamp)-\(random)"
    }
}
