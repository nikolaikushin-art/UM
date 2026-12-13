import SwiftUI

/// Studio → Offers and discounts: what is running now, so the front desk can
/// tell a client. Offers are created on web/desktop; they sync here, and the
/// order's discount sheet applies them (Models/Pricing.swift).
struct OffersView: View {
    @Environment(AppStore.self) private var store
    @State private var editing: Offer?

    private var canEdit: Bool { store.can(.offersManage) }

    private var offers: [Offer] {
        store.offers.sorted { $0.active != $1.active ? $0.active : $0.name < $1.name }
    }

    var body: some View {
        List {
            Section {
                Text(L10n.t(
                    "Akciją pritaikykite užsakyme: Mokėjimas → Taikyti nuolaidą; rezervuojant geriausia pasiūloma automatiškai. Rankinė nuolaida — su priežastimi; administratoriui iki \(Pricing.frontDeskManualLimitPercent) %. Akcijas kuria ir keičia vadovas.",
                    "Apply an offer on the order: Payment → Apply discount; a new booking suggests the best one. Manual discounts need a reason; the front desk may give up to \(Pricing.frontDeskManualLimitPercent)%. A manager creates and edits offers.",
                    "Акцию применяйте в заказе: Оплата → Применить скидку; при записи лучшая предлагается сама. Ручная скидка — с причиной; администратору до \(Pricing.frontDeskManualLimitPercent) %. Акции создаёт и меняет руководитель."
                ))
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                if canEdit {
                    Button {
                        editing = Offer(name: "", value: 10, createdAt: ISO8601DateFormatter().string(from: Date()))
                    } label: {
                        Label(L10n.t("Nauja akcija", "New offer", "Новая акция"), systemImage: "plus.circle.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
            .listRowBackground(Theme.surface)

            Section {
                if offers.isEmpty {
                    Text(L10n.t("Akcijų dar nėra.", "No offers yet.", "Акций пока нет."))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                }
                ForEach(offers) { offer in
                    if canEdit {
                        Button { editing = offer } label: { row(offer) }
                    } else {
                        row(offer)
                    }
                }
            }
            .listRowBackground(Theme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .navigationTitle(L10n.t("Akcijos ir nuolaidos", "Offers and discounts", "Акции и скидки"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { offer in
            OfferEditSheet(offer: offer)
        }
    }

    private func row(_ offer: Offer) -> some View {
        let block = Pricing.offerBlock(offer, service: offer.services.first ?? "", date: Date(), clientVisits: .max, code: offer.code)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(offer.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(terms(offer))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(offer.kind == .percent ? "−\(offer.value) %" : "−\(Formatters.money(offer.value))")
                    .font(.system(size: 15, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(block == nil ? Theme.accent : Theme.textTertiary)
                Text(status(block))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.vertical, 4)
    }

    private func status(_ block: Pricing.OfferBlock?) -> String {
        switch block {
        case .inactive: return L10n.t("Išjungta", "Off", "Выключена")
        case .notStarted: return L10n.t("Dar neprasidėjo", "Not started", "Ещё не началась")
        case .ended: return L10n.t("Pasibaigė", "Ended", "Закончилась")
        default: return L10n.t("Galioja", "Active", "Действует")
        }
    }

    private func terms(_ offer: Offer) -> String {
        var parts = [offer.services.isEmpty ? L10n.t("Visos paslaugos", "All services", "Все услуги") : offer.services.joined(separator: ", ")]
        if offer.startsOn != nil || offer.endsOn != nil { parts.append("\(offer.startsOn ?? "…") – \(offer.endsOn ?? "…")") }
        if !offer.code.isEmpty { parts.append(L10n.t("kodas \(offer.code)", "code \(offer.code)", "код \(offer.code)")) }
        if offer.minVisits > 0 {
            parts.append(L10n.t("po \(offer.minVisits) atliktų vizitų", "after \(offer.minVisits) completed visits", "после \(offer.minVisits) выполненных визитов"))
        }
        return parts.joined(separator: " · ")
    }
}

/// The manager's offer editor: same fields and validation as web and Android.
struct OfferEditSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let offer: Offer

    @State private var name = ""
    @State private var kind: Offer.Kind = .percent
    @State private var valueText = ""
    @State private var hasStart = false
    @State private var startDate = Date()
    @State private var hasEnd = false
    @State private var endDate = Date()
    @State private var code = ""
    @State private var minVisits = 0
    @State private var active = true
    @State private var services: Set<String> = []
    @State private var errorMessage: String?
    @State private var confirmDelete = false

    private var exists: Bool { store.offers.contains { $0.id == offer.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.t("Pavadinimas", "Name", "Название"), text: $name)
                    Picker(L10n.t("Nuolaidos tipas", "Discount type", "Тип скидки"), selection: $kind) {
                        Text(L10n.t("Procentai", "Percent", "Проценты")).tag(Offer.Kind.percent)
                        Text(L10n.t("Suma, €", "Amount, €", "Сумма, €")).tag(Offer.Kind.amount)
                    }
                    .onChange(of: kind) { _, next in valueText = next == .percent ? "10" : "20,00" }
                    HStack {
                        Text(kind == .percent ? "%" : Formatters.currencySymbol).foregroundStyle(Theme.textSecondary)
                        TextField("", text: $valueText).keyboardType(.decimalPad)
                    }
                }
                Section(L10n.t("Galiojimas", "Valid", "Срок действия")) {
                    Toggle(L10n.t("Nuo datos", "From a date", "С даты"), isOn: $hasStart)
                    if hasStart { DatePicker(L10n.t("Nuo", "From", "С"), selection: $startDate, displayedComponents: .date) }
                    Toggle(L10n.t("Iki datos (imtinai)", "Until a date (inclusive)", "По дату (включительно)"), isOn: $hasEnd)
                    if hasEnd { DatePicker(L10n.t("Iki", "Until", "По"), selection: $endDate, displayedComponents: .date) }
                }
                Section(L10n.t("Kam taikoma", "Who it is for", "Для кого")) {
                    TextField(L10n.t("Kodas (nebūtina)", "Code (optional)", "Код (необязательно)"), text: $code)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    Stepper(L10n.t("Atliktų vizitų: \(minVisits)", "Completed visits: \(minVisits)", "Выполненных визитов: \(minVisits)"), value: $minVisits, in: 0...100)
                    Toggle(L10n.t("Akcija aktyvi", "Offer active", "Акция активна"), isOn: $active)
                }
                Section(L10n.t("Paslaugos (nepažymėjus — visos)", "Services (none ticked = all)", "Услуги (ничего не выбрано — все)")) {
                    ForEach(store.services) { service in
                        Button {
                            if services.contains(service.name) { services.remove(service.name) } else { services.insert(service.name) }
                        } label: {
                            HStack {
                                Text(service.name).foregroundStyle(Theme.textPrimary)
                                Spacer()
                                if services.contains(service.name) {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                }
                            }
                        }
                    }
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(Theme.accent) }
                }
                if exists {
                    Section {
                        Button(role: .destructive) {
                            if confirmDelete {
                                store.deleteOffer(id: offer.id)
                                dismiss()
                            } else {
                                confirmDelete = true
                            }
                        } label: {
                            Text(confirmDelete ? L10n.t("Patvirtinti pašalinimą", "Confirm delete", "Подтвердить удаление") : L10n.t("Pašalinti", "Delete", "Удалить"))
                        }
                    }
                }
            }
            .navigationTitle(exists ? L10n.t("Akcija", "Offer", "Акция") : L10n.t("Nauja akcija", "New offer", "Новая акция"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Atšaukti", "Cancel", "Отмена")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Išsaugoti", "Save", "Сохранить")) { save() }.fontWeight(.semibold)
                }
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        name = offer.name
        kind = offer.kind
        valueText = offer.kind == .percent ? String(offer.value) : Formatters.moneyInput(offer.value)
        if let start = offer.startsOn { hasStart = true; startDate = CashClosings.dayRange(start).0 }
        if let end = offer.endsOn { hasEnd = true; endDate = CashClosings.dayRange(end).0 }
        code = offer.code
        minVisits = offer.minVisits
        active = offer.active
        services = Set(offer.services)
    }

    private func save() {
        var next = offer
        next.name = name
        next.kind = kind
        next.value = kind == .percent ? Int(valueText.split(whereSeparator: { $0 == "," || $0 == "." }).first ?? "") ?? 0 : Formatters.parseMoney(valueText) ?? 0
        next.startsOn = hasStart ? CashClosings.dayKey(startDate) : nil
        next.endsOn = hasEnd ? CashClosings.dayKey(endDate) : nil
        next.code = code.filter { !$0.isWhitespace }
        next.minVisits = minVisits
        next.active = active
        next.services = store.services.map(\.name).filter { services.contains($0) }
        if let error = store.saveOffer(next) {
            errorMessage = error
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        }
    }
}
