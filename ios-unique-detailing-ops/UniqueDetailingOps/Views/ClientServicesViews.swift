import SwiftUI

/// Studio → Online booking: the link and QR code clients book with, the
/// studio's web page, and this month's online requests. Same as web
/// (screens/ClientServices.tsx) and Android (ClientServicesScreens.kt).
struct OnlineBookingView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var showsQR = false
    @State private var copied = ""

    private var online: [Lead] {
        store.leads.filter { $0.source == .site }.sorted { $0.createdAt > $1.createdAt }
    }

    private var thisMonth: [Lead] {
        let start = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date())) ?? Date()
        return online.filter { $0.createdAt >= start }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label(L10n.t("Klientai registruojasi patys, 24/7", "Clients book themselves, 24/7", "Клиенты записываются сами, 24/7"), systemImage: "calendar.badge.checkmark")
                        .font(.app(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(L10n.t(
                        "Laisvi laikai skaičiuojami pagal boksų užimtumą. Registracija iškart atsiranda kalendoriuje ir užklausose (šaltinis „Svetainė“). Ilgos paslaugos (>9 val.) tampa užklausa perskambinti.",
                        "Free times come from bay occupancy. A booking lands in the calendar and in leads (source “Website”) at once. Long services (>9 h) become a call-back request.",
                        "Свободное время считается по загрузке боксов. Запись сразу попадает в календарь и в заявки (источник «Сайт»). Длинные услуги (>9 ч) становятся заявкой на звонок."
                    ))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    Text(PublicLinks.bookingURL)
                        .font(.app(size: 13, weight: .medium).monospaced())
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                }
                linkButtons(PublicLinks.bookingURL, key: "book")
                Button {
                    withAnimation { showsQR.toggle() }
                } label: {
                    Label(showsQR ? L10n.t("Slėpti QR kodą", "Hide QR code", "Скрыть QR-код") : L10n.t("Rodyti QR kodą", "Show QR code", "Показать QR-код"), systemImage: "qrcode")
                        .font(.app(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                if showsQR {
                    VStack(spacing: 8) {
                        PairingQRCode(text: PublicLinks.bookingURL)
                            .frame(maxWidth: 240)
                        Text(L10n.t("Atspausdinkite prie kasos, ant vizitinių ar „Instagram“ istorijoje.", "Print it at the desk, on business cards or in an Instagram story.", "Распечатайте на ресепшене, на визитках или в сторис Instagram."))
                            .font(.app(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .listRowBackground(Theme.surface)

            if store.role == .manager, PublicLinks.available(store.sync) {
                BookingSettingsSection()
            }

            Section(L10n.t("Studijos puslapis", "Studio web page", "Страница студии")) {
                Text(L10n.t("Paslaugos, kainos, darbo laikas, kontaktai ir registracijos mygtukas — viename puslapyje.", "Services, prices, hours, contacts and a booking button — on one page.", "Услуги, цены, часы работы, контакты и кнопка записи — на одной странице."))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                linkButtons(PublicLinks.studioURL, key: "studio")
            }
            .listRowBackground(Theme.surface)

            Section(L10n.t("Šį mėnesį", "This month", "В этом месяце")) {
                HStack {
                    StatBlock(caption: L10n.t("Užklausos", "Requests", "Заявки"), value: "\(thisMonth.count)")
                    StatBlock(caption: L10n.t("Registracijos", "Bookings", "Записи"), value: "\(thisMonth.filter(\.isConverted).count)", tint: Theme.success)
                    StatBlock(caption: L10n.t("Vertė", "Value", "Сумма"), value: Formatters.money(value))
                }
                ForEach(online.prefix(10)) { lead in
                    HStack(spacing: 10) {
                        Circle().fill(lead.isConverted ? Theme.success : Theme.warning).frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(lead.fullName) · \(lead.serviceName)")
                                .font(.app(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Text(lead.note)
                                .font(.app(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                }
            }
            .listRowBackground(Theme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .navigationTitle(L10n.t("Registracija internetu", "Online booking", "Онлайн-запись"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var value: Int {
        let ids = Set(thisMonth.compactMap(\.convertedJobID))
        return store.jobs.filter { ids.contains($0.id) }.reduce(0) { $0 + max($1.price - $1.discount, 0) }
    }

    private func linkButtons(_ url: String, key: String) -> some View {
        HStack(spacing: 8) {
            Button {
                UIPasteboard.general.string = url
                copied = key
                Task {
                    try? await Task.sleep(for: .seconds(1.6))
                    if copied == key { copied = "" }
                }
            } label: {
                Label(copied == key ? L10n.t("Nukopijuota", "Copied", "Скопировано") : L10n.t("Kopijuoti", "Copy", "Копировать"), systemImage: copied == key ? "checkmark" : "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            ShareLink(item: url) {
                Label(L10n.t("Siųsti", "Send", "Отправить"), systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button {
                if let link = URL(string: url) { openURL(link) }
            } label: {
                Label(L10n.t("Atidaryti", "Open", "Открыть"), systemImage: "safari")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .font(.app(size: 13, weight: .semibold))
        .tint(Theme.textPrimary)
        .labelStyle(.titleAndIcon)
    }
}

/// Studio → Gift cards: sell, send, redeem and (manager) cancel.
struct GiftCardsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL

    @State private var gifts: [PublicLinks.Gift]?
    @State private var amount = 10_000
    @State private var custom = ""
    @State private var recipient = ""
    @State private var buyer = ""
    @State private var message = ""
    @State private var months = 12
    @State private var phone = ""
    @State private var made: (url: String, code: String, phone: String)?
    @State private var redeemCode = ""
    @State private var redeemAmount = ""
    @State private var note: String?
    @State private var error: String?
    @State private var busy = false

    private let amounts = [5_000, 10_000, 15_000, 25_000, 50_000]

    private var chosenAmount: Int {
        let text = custom.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        if let euros = Double(text), !text.isEmpty { return Int((euros * 100).rounded()) }
        return amount
    }

    private var outstanding: Int {
        (gifts ?? []).filter { !$0.isExpired }.reduce(0) { $0 + $1.balance }
    }

    var body: some View {
        List {
            if !PublicLinks.available(store.sync) {
                Section {
                    Text(L10n.t("Klientų puslapius kuria serveris. Susiekite šį įrenginį: Studija → Sinchronizavimas.", "Client pages are made by the server. Link this device: Studio → Sync.", "Страницы для клиентов создаёт сервер. Подключите устройство: Студия → Синхронизация."))
                        .font(.app(size: 14))
                        .foregroundStyle(Theme.textSecondary)
                }
                .listRowBackground(Theme.surface)
            } else {
                if let error {
                    Section { InlineErrorBanner(message: error) }
                        .listRowBackground(Color.clear)
                }
                newCardSection
                redeemSection
                soldSection
                PackagesSections()
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .navigationTitle(L10n.t("Kuponai ir abonementai", "Gift cards & packages", "Сертификаты и абонементы"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await reload() }
        .refreshable { await reload() }
    }

    private var newCardSection: some View {
        Section(L10n.t("Naujas kuponas", "New gift card", "Новый сертификат")) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(amounts, id: \.self) { value in
                        let selected = custom.isEmpty && amount == value
                        Button {
                            amount = value
                            custom = ""
                        } label: {
                            Text(Formatters.money(value))
                                .font(.app(size: 14, weight: .semibold))
                                .foregroundStyle(selected ? .white : Theme.textPrimary)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .background(selected ? Theme.accent : Theme.surfaceElevated, in: .capsule)
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
            TextField(L10n.t("Kita suma, €", "Other amount, €", "Другая сумма, €"), text: $custom)
                .keyboardType(.decimalPad)
            TextField(L10n.t("Kam skirta", "For", "Кому"), text: $recipient)
            TextField(L10n.t("Pirkėjas", "Bought by", "Покупатель"), text: $buyer)
            TextField(L10n.t("Palinkėjimas", "Message", "Пожелание"), text: $message, axis: .vertical)
            Picker(L10n.t("Galioja", "Valid for", "Действует"), selection: $months) {
                ForEach([6, 12, 24], id: \.self) { value in
                    Text(L10n.t("\(value) mėn.", "\(value) months", "\(value) мес.")).tag(value)
                }
            }
            TextField(L10n.t("Siųsti telefonu (neprivaloma)", "Send to phone (optional)", "Отправить на телефон (необязательно)"), text: $phone)
                .keyboardType(.phonePad)
            PrimaryActionButton(
                title: busy ? L10n.t("Kuriama…", "Creating…", "Создаём…") : L10n.t("Sukurti kuponą · \(Formatters.money(chosenAmount))", "Create gift card · \(Formatters.money(chosenAmount))", "Создать сертификат · \(Formatters.money(chosenAmount))"),
                systemImage: "gift.fill",
                isEnabled: !busy && chosenAmount >= 500 && store.can(.paymentsCreate)
            ) {
                Task { await create() }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            Text(L10n.t("Mokėjimą už kuponą užregistruokite kaip įprastai (kasa).", "Record the payment for the card as usual (cash desk).", "Оплату за сертификат проведите как обычно (касса)."))
                .font(.app(size: 12))
                .foregroundStyle(Theme.textTertiary)
            if let made {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("Kuponas sukurtas", "Gift card created", "Сертификат создан") + " · \(made.code)")
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.success)
                    HStack(spacing: 8) {
                        if let whatsApp = PublicLinks.whatsApp(phone: made.phone, text: PublicLinks.giftMessage(url: made.url)) {
                            Button("WhatsApp") { openURL(whatsApp) }
                                .buttonStyle(.borderedProminent)
                                .tint(Color(red: 0.145, green: 0.827, blue: 0.4))
                        }
                        ShareLink(item: PublicLinks.giftMessage(url: made.url)) {
                            Label(L10n.t("Siųsti", "Send", "Отправить"), systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.bordered)
                        Button(L10n.t("Atidaryti / PDF", "Open / PDF", "Открыть / PDF")) {
                            if let link = URL(string: made.url) { openURL(link) }
                        }
                        .buttonStyle(.bordered)
                    }
                    .font(.app(size: 13, weight: .semibold))
                    .tint(Theme.textPrimary)
                }
            }
        }
        .listRowBackground(Theme.surface)
    }

    private var redeemSection: some View {
        Section(L10n.t("Panaudoti kuponą", "Redeem a gift card", "Погасить сертификат")) {
            TextField("ABCD-EFGH", text: $redeemCode)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.app(size: 16).monospaced())
            TextField(L10n.t("Suma, €", "Amount, €", "Сумма, €"), text: $redeemAmount)
                .keyboardType(.decimalPad)
            Button(L10n.t("Nurašyti", "Charge", "Списать")) {
                Task { await redeem() }
            }
            .font(.app(size: 15, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .disabled(redeemCode.isEmpty || redeemAmount.isEmpty || !store.can(.paymentsCreate))
            if let note {
                Text(note)
                    .font(.app(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.success)
            }
        }
        .listRowBackground(Theme.surface)
    }

    private var soldSection: some View {
        Section {
            if gifts == nil {
                ProgressView().frame(maxWidth: .infinity)
            } else if gifts?.isEmpty == true {
                Text(L10n.t("Kuponų dar nėra.", "No gift cards yet.", "Сертификатов пока нет."))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textTertiary)
            }
            ForEach(gifts ?? []) { gift in
                Button {
                    if let link = URL(string: PublicLinks.giftURL(gift.token)) { openURL(link) }
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(gift.code) · \(Formatters.money(gift.amount))")
                                .font(.app(size: 14, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Theme.textPrimary)
                            if !gift.recipient.isEmpty {
                                Text(gift.recipient)
                                    .font(.app(size: 12))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        Spacer()
                        Text(gift.isExpired ? L10n.t("Pasibaigęs", "Expired", "Истёк") : Formatters.money(gift.balance))
                            .font(.app(size: 14, weight: .semibold).monospacedDigit())
                            .foregroundStyle(gift.isExpired || gift.balance == 0 ? Theme.textTertiary : Theme.success)
                    }
                }
                .swipeActions {
                    if store.role == .manager {
                        Button(role: .destructive) {
                            Task {
                                do {
                                    try await PublicLinks.revoke(store.sync, token: gift.token)
                                    await reload()
                                } catch let failure as PublicLinks.Failure {
                                    error = failure.message
                                } catch {}
                            }
                        } label: {
                            Label(L10n.t("Anuliuoti", "Cancel", "Аннулировать"), systemImage: "xmark.circle")
                        }
                    }
                }
            }
        } header: {
            HStack {
                Text(L10n.t("Parduoti kuponai", "Gift cards sold", "Проданные сертификаты"))
                Spacer()
                Text(L10n.t("Neišnaudota \(Formatters.money(outstanding))", "Outstanding \(Formatters.money(outstanding))", "Не погашено \(Formatters.money(outstanding))"))
            }
        }
        .listRowBackground(Theme.surface)
    }

    private func reload() async {
        guard PublicLinks.available(store.sync) else { return }
        do {
            gifts = try await PublicLinks.gifts(store.sync)
        } catch let failure as PublicLinks.Failure {
            error = failure.message
            gifts = gifts ?? []
        } catch {}
    }

    private func create() async {
        busy = true
        error = nil
        defer { busy = false }
        do {
            let result = try await PublicLinks.createGift(store.sync, amount: chosenAmount, recipient: recipient, buyer: buyer, message: message, months: months)
            made = (result.url, result.code, phone)
            recipient = ""; buyer = ""; message = ""; custom = ""; phone = ""
            await reload()
        } catch let failure as PublicLinks.Failure {
            error = failure.message
        } catch {}
    }

    private func redeem() async {
        note = nil
        error = nil
        let euros = Double(redeemAmount.replacingOccurrences(of: ",", with: ".")) ?? 0
        let cents = Int((euros * 100).rounded())
        guard cents > 0 else { return }
        do {
            let balance = try await PublicLinks.redeemGift(store.sync, code: redeemCode.trimmingCharacters(in: .whitespaces), amount: cents)
            note = L10n.t("Nurašyta \(Formatters.money(cents)). Likutis \(Formatters.money(balance)).", "Charged \(Formatters.money(cents)). Balance \(Formatters.money(balance)).", "Списано \(Formatters.money(cents)). Остаток \(Formatters.money(balance)).")
            redeemCode = ""; redeemAmount = ""
            await reload()
        } catch let failure as PublicLinks.Failure {
            error = failure.message
        } catch {}
    }
}

/// Prepaid visit packages inside "Gift cards & packages".
private struct PackagesSections: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL

    @State private var packages: [PublicLinks.Package]?
    @State private var title = L10n.t("4 plovimai", "4 washes", "4 мойки")
    @State private var visits = 4
    @State private var months = 6
    @State private var price = ""
    @State private var client = ""
    @State private var phone = ""
    @State private var made: (url: String, code: String, phone: String)?
    @State private var code = ""
    @State private var note: String?
    @State private var error: String?
    @State private var busy = false

    private struct Preset: Identifiable {
        let title: String
        let visits: Int
        let months: Int
        var id: String { title }
    }

    private var presets: [Preset] {
        [
            Preset(title: L10n.t("4 plovimai", "4 washes", "4 мойки"), visits: 4, months: 6),
            Preset(title: L10n.t("Keraminės dangos priežiūra (metai)", "Ceramic coating care (a year)", "Уход за керамикой (год)"), visits: 4, months: 12),
            Preset(title: L10n.t("10 plovimų", "10 washes", "10 моек"), visits: 10, months: 12),
        ]
    }

    var body: some View {
        Group {
            if let error {
                Section { InlineErrorBanner(message: error) }
                    .listRowBackground(Color.clear)
            }
            Section(L10n.t("Naujas abonementas", "New package", "Новый абонемент")) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(presets) { preset in
                            let selected = title == preset.title
                            Button {
                                title = preset.title; visits = preset.visits; months = preset.months
                            } label: {
                                Text(preset.title)
                                    .font(.app(size: 13, weight: .semibold))
                                    .foregroundStyle(selected ? .white : Theme.textPrimary)
                                    .padding(.horizontal, 12)
                                    .frame(height: 34)
                                    .background(selected ? Theme.accent : Theme.surfaceElevated, in: .capsule)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                }
                TextField(L10n.t("Pavadinimas", "Name", "Название"), text: $title)
                Stepper(L10n.t("Vizitai: \(visits)", "Visits: \(visits)", "Визиты: \(visits)"), value: $visits, in: 1...100)
                Stepper(L10n.t("Galioja: \(months) mėn.", "Valid: \(months) months", "Срок: \(months) мес."), value: $months, in: 1...36)
                TextField(L10n.t("Kaina, €", "Price, €", "Цена, €"), text: $price)
                    .keyboardType(.decimalPad)
                TextField(L10n.t("Klientas", "Client", "Клиент"), text: $client)
                TextField(L10n.t("Siųsti telefonu (neprivaloma)", "Send to phone (optional)", "Отправить на телефон (необязательно)"), text: $phone)
                    .keyboardType(.phonePad)
                PrimaryActionButton(
                    title: busy ? L10n.t("Kuriama…", "Creating…", "Создаём…") : L10n.t("Sukurti abonementą", "Create package", "Создать абонемент"),
                    systemImage: "repeat",
                    isEnabled: !busy && title.trimmingCharacters(in: .whitespaces).count >= 2 && store.can(.paymentsCreate)
                ) {
                    Task { await create() }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                if let made {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.t("Abonementas sukurtas", "Package created", "Абонемент создан") + " · \(made.code)")
                            .font(.app(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.success)
                        HStack(spacing: 8) {
                            if let whatsApp = PublicLinks.whatsApp(phone: made.phone, text: PublicLinks.packageMessage(url: made.url)) {
                                Button("WhatsApp") { openURL(whatsApp) }
                                    .buttonStyle(.borderedProminent)
                                    .tint(Color(red: 0.145, green: 0.827, blue: 0.4))
                            }
                            ShareLink(item: PublicLinks.packageMessage(url: made.url)) {
                                Label(L10n.t("Siųsti", "Send", "Отправить"), systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.bordered)
                            Button(L10n.t("Atidaryti", "Open", "Открыть")) {
                                if let link = URL(string: made.url) { openURL(link) }
                            }
                            .buttonStyle(.bordered)
                        }
                        .font(.app(size: 13, weight: .semibold))
                        .tint(Theme.textPrimary)
                    }
                }
            }
            .listRowBackground(Theme.surface)

            Section(L10n.t("Pažymėti vizitą", "Mark a visit", "Отметить визит")) {
                TextField("ABCD-EFGH", text: $code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.app(size: 16).monospaced())
                Button(L10n.t("Nurašyti vieną vizitą", "Use one visit", "Списать один визит")) {
                    Task { await visit() }
                }
                .font(.app(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .disabled(code.isEmpty)
                if let note {
                    Text(note)
                        .font(.app(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.success)
                }
            }
            .listRowBackground(Theme.surface)

            Section(L10n.t("Parduoti abonementai", "Packages sold", "Проданные абонементы")) {
                if packages == nil {
                    ProgressView().frame(maxWidth: .infinity)
                } else if packages?.isEmpty == true {
                    Text(L10n.t("Abonementų dar nėra.", "No packages yet.", "Абонементов пока нет."))
                        .font(.app(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                }
                ForEach(packages ?? []) { item in
                    Button {
                        if let link = URL(string: PublicLinks.packageURL(item.token)) { openURL(link) }
                    } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(item.code) · \(item.title)")
                                    .font(.app(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                if !item.client.isEmpty {
                                    Text(item.client)
                                        .font(.app(size: 12))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                            Spacer()
                            Text(item.isExpired ? L10n.t("Pasibaigęs", "Expired", "Истёк") : "\(item.remaining)/\(item.visits)")
                                .font(.app(size: 14, weight: .semibold).monospacedDigit())
                                .foregroundStyle(item.isExpired || item.remaining == 0 ? Theme.textTertiary : Theme.success)
                        }
                    }
                    .swipeActions {
                        if store.role == .manager {
                            Button(role: .destructive) {
                                Task {
                                    do {
                                        try await PublicLinks.revoke(store.sync, token: item.token)
                                        await reload()
                                    } catch let failure as PublicLinks.Failure {
                                        error = failure.message
                                    } catch {}
                                }
                            } label: {
                                Label(L10n.t("Anuliuoti", "Cancel", "Аннулировать"), systemImage: "xmark.circle")
                            }
                        }
                    }
                }
            }
            .listRowBackground(Theme.surface)
        }
        .task { await reload() }
    }

    private func reload() async {
        do {
            packages = try await PublicLinks.packages(store.sync)
        } catch let failure as PublicLinks.Failure {
            error = failure.message
            packages = packages ?? []
        } catch {}
    }

    private func create() async {
        busy = true
        error = nil
        defer { busy = false }
        let euros = Double(price.replacingOccurrences(of: ",", with: ".")) ?? 0
        do {
            let result = try await PublicLinks.createPackage(store.sync, title: title.trimmingCharacters(in: .whitespaces), visits: visits, amount: Int((euros * 100).rounded()), client: client, months: months)
            made = (result.url, result.code, phone)
            client = ""; phone = ""; price = ""
            await reload()
        } catch let failure as PublicLinks.Failure {
            error = failure.message
        } catch {}
    }

    private func visit() async {
        note = nil
        error = nil
        do {
            let result = try await PublicLinks.markVisit(store.sync, code: code.trimmingCharacters(in: .whitespaces))
            note = L10n.t("Vizitas pažymėtas: \(result.title). Liko \(result.remaining) iš \(result.visits).", "Visit marked: \(result.title). \(result.remaining) of \(result.visits) left.", "Визит отмечен: \(result.title). Осталось \(result.remaining) из \(result.visits).")
            code = ""
            await reload()
        } catch let failure as PublicLinks.Failure {
            error = failure.message
        } catch {}
    }
}

/// Online booking → settings (manager): on/off, opening hours, Google review link, note.
private struct BookingSettingsSection: View {
    @Environment(AppStore.self) private var store
    @State private var settings: PublicLinks.BookingSettings?
    @State private var saved: PublicLinks.BookingSettings?
    @State private var error: String?
    @State private var busy = false

    private static let order = [1, 2, 3, 4, 5, 6, 0]
    private static let times: [String] = (0...36).map { index in
        let minutes = 5 * 60 + index * 30
        return String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    private func dayName(_ day: Int) -> String {
        [
            L10n.t("Sekmadienis", "Sunday", "Воскресенье"), L10n.t("Pirmadienis", "Monday", "Понедельник"),
            L10n.t("Antradienis", "Tuesday", "Вторник"), L10n.t("Trečiadienis", "Wednesday", "Среда"),
            L10n.t("Ketvirtadienis", "Thursday", "Четверг"), L10n.t("Penktadienis", "Friday", "Пятница"),
            L10n.t("Šeštadienis", "Saturday", "Суббота"),
        ][day]
    }

    var body: some View {
        Section {
            if let error {
                Text(error)
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.accent)
            }
            if let binding = Binding($settings) {
                Toggle(L10n.t("Registracija internetu įjungta", "Online booking is on", "Онлайн-запись включена"), isOn: binding.enabled)
                    .tint(Theme.accent)
                ForEach(Self.order, id: \.self) { day in
                    dayRow(day, binding: binding)
                }
                Text(L10n.t("Valstybinėmis šventėmis registracija uždaryta automatiškai.", "Public holidays are closed automatically.", "В государственные праздники запись закрыта автоматически."))
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                VStack(alignment: .leading, spacing: 4) {
                    TextField(L10n.t("Google atsiliepimo nuoroda (https://…)", "Google review link (https://…)", "Ссылка на отзыв в Google (https://…)"), text: binding.reviewUrl)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text(L10n.t("Google verslo profilis → „Gauti daugiau atsiliepimų“ → nukopijuokite nuorodą.", "Google Business Profile → “Get more reviews” → copy the link.", "Профиль компании Google → «Получить больше отзывов» → скопируйте ссылку."))
                        .font(.app(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                }
                TextField(L10n.t("Pastaba klientams", "Note for clients", "Заметка для клиентов"), text: binding.bookingNote, axis: .vertical)
                Button {
                    Task { await save() }
                } label: {
                    HStack {
                        if busy { ProgressView() }
                        Text(settings == saved ? L10n.t("Išsaugota", "Saved", "Сохранено") : L10n.t("Išsaugoti", "Save", "Сохранить"))
                            .font(.app(size: 15, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(busy || settings == saved)
                .foregroundStyle(settings == saved ? Theme.textTertiary : Theme.accent)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } header: {
            Text(L10n.t("Nustatymai", "Settings", "Настройки"))
        }
        .listRowBackground(Theme.surface)
        .task {
            guard settings == nil else { return }
            do {
                let loaded = try await PublicLinks.bookingSettings(store.sync)
                settings = loaded
                saved = loaded
            } catch let failure as PublicLinks.Failure {
                error = failure.message
            } catch {}
        }
    }

    private func dayRow(_ day: Int, binding: Binding<PublicLinks.BookingSettings>) -> some View {
        let current = binding.wrappedValue.hours[day]
        return VStack(alignment: .leading, spacing: 6) {
            Toggle(dayName(day), isOn: Binding(
                get: { current != nil },
                set: { open in binding.wrappedValue.hours[day] = open ? ("09:00", "18:00") : nil }
            ))
            .tint(Theme.accent)
            if let current {
                HStack {
                    Picker(L10n.t("Nuo", "From", "С"), selection: Binding(
                        get: { current.0 },
                        set: { binding.wrappedValue.hours[day] = ($0, current.1) }
                    )) {
                        ForEach(Self.times, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.menu)
                    Text("–").foregroundStyle(Theme.textTertiary)
                    Picker(L10n.t("Iki", "To", "До"), selection: Binding(
                        get: { current.1 },
                        set: { binding.wrappedValue.hours[day] = (current.0, $0) }
                    )) {
                        ForEach(Self.times, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.menu)
                }
                .labelsHidden()
                .tint(Theme.textPrimary)
            }
        }
    }

    private func save() async {
        guard let settings else { return }
        error = nil
        for day in Self.order {
            if let pair = settings.hours[day], !(pair.0 < pair.1) {
                error = L10n.t("\(dayName(day)): pabaiga turi būti vėliau nei pradžia.", "\(dayName(day)): closing must be after opening.", "\(dayName(day)): закрытие должно быть позже открытия.")
                return
            }
        }
        let review = settings.reviewUrl.trimmingCharacters(in: .whitespaces)
        if !review.isEmpty, !review.hasPrefix("https://") {
            error = L10n.t("Atsiliepimo nuoroda turi prasidėti https://", "The review link must start with https://", "Ссылка на отзыв должна начинаться с https://")
            return
        }
        busy = true
        defer { busy = false }
        do {
            try await PublicLinks.saveBookingSettings(store.sync, settings)
            saved = settings
        } catch let failure as PublicLinks.Failure {
            error = failure.message
        } catch {}
    }
}
