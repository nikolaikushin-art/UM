import SwiftUI

// MARK: - Service catalog

/// The studio price list. The manager can edit prices and durations inline;
/// everyone else sees it read-only.
struct ServiceCatalogView: View {
    @Environment(AppStore.self) private var store

    @State private var editingService: ServiceItem?
    @State private var isAdding = false

    /// Price list grouped by physical zone (zone → its services); services of
    /// no zone (or of a removed zone) are listed last.
    private var groups: [(title: String, services: [ServiceItem])] {
        var result: [(String, [ServiceItem])] = Zones.activeZones(store.zones).map { zone in
            (Zones.zoneTitle(zone.name), store.services.filter { Zones.serviceZoneID($0, zones: store.zones) == zone.id })
        }
        let rest = store.services.filter { Zones.serviceZoneID($0, zones: store.zones) == nil }
        if !rest.isEmpty { result.append((L10n.t("Visos zonos", "All zones", "Все зоны"), rest)) }
        return result.filter { !$0.1.isEmpty }
    }

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(groups, id: \.title) { group in
                        Text(group.title.uppercased())
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.top, 8)
                            .padding(.leading, 4)
                        ForEach(group.services) { service in
                            Button {
                                if store.can(.pricesEdit) {
                                    editingService = service
                                }
                            } label: {
                                ServiceRow(service: service, canEdit: store.can(.pricesEdit))
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .scrollPageWidth(720)
            }
        }
        .navigationTitle(L10n.t("Paslaugų kainoraštis", "Service prices", "Прайс услуг"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            if store.can(.pricesEdit) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isAdding = true
                    } label: {
                        Label(L10n.t("Nauja paslauga", "New service", "Новая услуга"), systemImage: "plus")
                    }
                    .accessibilityIdentifier("services.add")
                }
            }
        }
        .sheet(item: $editingService) { service in
            EditServiceSheet(service: service)
        }
        .sheet(isPresented: $isAdding) {
            EditServiceSheet(service: ServiceItem(name: "", price: 0, hours: 2, steps: []), isNew: true)
        }
    }
}

struct ServiceRow: View {
    let service: ServiceItem
    let canEdit: Bool

    var body: some View {
        HStack(spacing: 12) {
            VehicleThumbnail(assetName: service.assetName, width: 54, height: 54, cornerRadius: 12)

            VStack(alignment: .leading, spacing: 3) {
                Text(service.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(L10n.t("Etapų: \(service.steps.count)", "\(service.steps.count) steps", "\(service.steps.count) этапов"))
                    Text("·")
                    Text(Formatters.duration(seconds: Int(service.hours * 3600)))
                    if let months = service.repeatMonths {
                        Text(L10n.t("· priminimas po \(months) mėn.", "· reminder in \(months) mo", "· напоминание через \(months) мес"))
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 3) {
                Text(Formatters.servicePrice(service.price))
                    .font(.system(size: 15, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                if service.price > 0 {
                    Text(Formatters.netPriceLabel(service.price))
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textTertiary)
                }
                if canEdit {
                    HStack(spacing: 4) {
                        Image(systemName: "pencil")
                            .font(.system(size: 9, weight: .bold))
                        Text(L10n.t("keisti", "change", "изменить"))
                            .font(.system(size: 10))
                    }
                    .foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .brandCard()
    }
}

/// Name, zone, price and duration editor for one catalog service (manager
/// only). Existing services can be renamed and deleted here too.
struct EditServiceSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State var service: ServiceItem
    var isNew: Bool = false
    @State private var priceText: String = ""
    @State private var hoursText: String = ""
    @State private var zoneID: String = ""
    @State private var errorMessage: String?
    @State private var isConfirmingDelete = false

    private var activeZones: [Zone] { Zones.activeZones(store.zones) }

    private var nameError: String? {
        store.serviceNameError(service.name, except: isNew ? nil : service.id)
    }

    /// Hours typed with a comma or a dot, inside the zone's range (Klijavimas
    /// 6–72 h, others 0.5–12 h); nil otherwise.
    private var parsedHours: Double? {
        guard let hours = Double(hoursText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)),
              Zones.durationRange(zoneID: zoneID).contains(hours) else { return nil }
        return hours
    }

    private var canSave: Bool {
        !zoneID.isEmpty && nameError == nil && parsedHours != nil
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        // 1. The physical zone where the service is done.
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Zona", "Zone", "Зона"))
                            if activeZones.isEmpty {
                                Text(L10n.t("Nėra aktyvių zonų. Įjunkite zoną skiltyje „Zonos ir boksai“.", "No active zones. Turn one on in Zones and bays.", "Нет активных зон. Включите зону в разделе «Зоны и боксы»."))
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.warning)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else if activeZones.count <= 3 {
                                Picker(L10n.t("Zona", "Zone", "Зона"), selection: $zoneID) {
                                    ForEach(activeZones) { zone in
                                        Text(Zones.zoneTitle(zone.name)).tag(zone.id)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .accessibilityIdentifier("service.zone")
                            } else {
                                // Four or more zones do not fit a segmented control on a phone.
                                Picker(L10n.t("Zona", "Zone", "Зона"), selection: $zoneID) {
                                    ForEach(activeZones) { zone in
                                        Text(Zones.zoneTitle(zone.name)).tag(zone.id)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(Theme.accent)
                                .lineLimit(1)
                                .accessibilityIdentifier("service.zone")
                            }
                        }
                        .brandCard()

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Paslauga", "Service", "Услуга"))
                            TextField(L10n.t("Pavadinimas", "Name", "Название"), text: $service.name)
                                .font(.system(size: 16, weight: .semibold))
                                .textInputAutocapitalization(.sentences)
                                .submitLabel(.done)
                                .padding(.horizontal, 14)
                                .frame(height: 50)
                                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                                .accessibilityIdentifier("service.name")
                            // Only a clash is worth saying while typing; an empty
                            // name simply keeps Save disabled.
                            if let nameError, !service.name.trimmingCharacters(in: .whitespaces).isEmpty {
                                Text(nameError)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.accent)
                            }
                            if !isNew {
                                Text(L10n.t("Pervadinus, pakeitimas pritaikomas akcijoms ir atviroms užklausoms. Jau sukurti užsakymai išlaiko seną pavadinimą.", "A rename carries over to offers and open leads. Existing orders keep the old name.", "Переименование применяется к акциям и открытым заявкам. Уже созданные заказы сохраняют старое название."))
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Text(L10n.t("Kontroliniame sąraše etapų: \(service.steps.count)", "\(service.steps.count) steps in the checklist", "\(service.steps.count) этапов в чек-листе"))
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .brandCard()

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Kaina ir trukmė", "Price and duration", "Цена и длительность"))
                            HStack(spacing: 8) {
                                TextField(L10n.t("Kaina", "Price", "Цена"), text: $priceText)
                                    .keyboardType(.decimalPad)
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.textPrimary)
                                Text(Formatters.currencySymbol)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 52)
                            .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))

                            HStack(spacing: 8) {
                                TextField(L10n.t("Valandos", "Hours", "Часы"), text: $hoursText)
                                    .keyboardType(.decimalPad)
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.textPrimary)
                                Text(L10n.t("val.", "h", "ч"))
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 52)
                            .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))

                            if parsedHours == nil, !hoursText.isEmpty {
                                Text(L10n.t("Šios zonos trukmė: \(Zones.durationRangeText(zoneID: zoneID))", "Duration for this zone: \(Zones.durationRangeText(zoneID: zoneID))", "Длительность для этой зоны: \(Zones.durationRangeText(zoneID: zoneID))"))
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                        .brandCard()

                        if let errorMessage {
                            InlineErrorBanner(message: errorMessage)
                        }

                        if !isNew {
                            Button(role: .destructive) {
                                isConfirmingDelete = true
                            } label: {
                                Label(L10n.t("Pašalinti paslaugą", "Delete service", "Удалить услугу"), systemImage: "trash")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.accent)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 50)
                                    .background(Theme.accent.opacity(0.08), in: .rect(cornerRadius: Theme.controlRadius))
                            }
                            .buttonStyle(.pressable)
                            .accessibilityIdentifier("service.delete")
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 40)
                    .scrollPageWidth(560)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(L10n.t("Redagavimas", "Editing", "Редактирование"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Atšaukti", "Cancel", "Отмена")) { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Išsaugoti", "Save", "Сохранить")) { save() }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .disabled(!canSave)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .confirmationDialog(
                L10n.t("Pašalinti „\(service.name)“?", "Delete “\(service.name)”?", "Удалить «\(service.name)»?"),
                isPresented: $isConfirmingDelete,
                titleVisibility: .visible
            ) {
                Button(L10n.t("Pašalinti", "Delete", "Удалить"), role: .destructive) {
                    store.deleteService(id: service.id)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    dismiss()
                }
                Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) {}
            } message: {
                Text(L10n.t("Paslauga dings iš kainoraščio. Jau sukurti užsakymai nepasikeis.", "The service leaves the price list. Existing orders stay as they are.", "Услуга исчезнет из прайса. Уже созданные заказы не изменятся."))
            }
        }
        .brandAppearance()
        .presentationContentInteraction(.scrolls)
        .onAppear {
            priceText = Formatters.moneyInput(service.price)
            hoursText = formatHours(service.hours)
            zoneID = Zones.serviceZoneID(service, zones: store.zones) ?? activeZones.first?.id ?? ""
        }
    }

    private func formatHours(_ hours: Double) -> String {
        hours.truncatingRemainder(dividingBy: 1) == 0
            ? "\(Int(hours))"
            // Up to two decimals, so 0.25 h is not shown (and saved back) as 0,3.
            : String(format: "%.2f", hours)
                .replacingOccurrences(of: "0+$", with: "", options: .regularExpression)
                .replacingOccurrences(of: ".", with: ",")
    }

    private func save() {
        guard canSave, let hours = parsedHours else { return }
        var updated = service
        // An emptied price field means 0 (free / price on request), not "keep the old one".
        let trimmedPrice = priceText.trimmingCharacters(in: .whitespaces)
        if trimmedPrice.isEmpty {
            updated.price = 0
        } else if let price = Formatters.parseMoney(trimmedPrice) {
            updated.price = max(price, 0)
        } else {
            errorMessage = L10n.t("Neteisinga kaina", "Invalid price", "Неверная цена")
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
        }
        updated.hours = hours
        updated.zoneId = zoneID.isEmpty ? nil : zoneID
        updated.name = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)

        let error = isNew ? store.addService(updated) : store.updateService(updated)
        if let error {
            errorMessage = error
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

// MARK: - Reports

/// Manager reports: five blocks and nothing more. Every number is a plain sum
/// of what was already entered in orders — no double data entry exists.
struct ReportsView: View {
    @Environment(AppStore.self) private var store

    /// Generated spreadsheet waiting for the system share sheet.
    @State private var document: ShareableDocument?
    @State private var exportError: String?

    private var monthJobs: [Job] {
        let calendar = Calendar.current
        let monthStart = calendar.dateInterval(of: .month, for: Date())?.start ?? Date()
        return store.jobsCompleted(from: monthStart, to: Date().addingTimeInterval(86_400))
    }

    var body: some View {
        Group {
            ScrollView {
                VStack(spacing: 14) {
                    TopAnchor()
                    if let exportError {
                        InlineErrorBanner(message: exportError)
                    }
                    revenueCard
                    CashUpCard()
                    ordersCard
                    debtsCard
                    teamCard
                    topServicesCard
                    exportCard
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .scrollPageWidth(720)
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle(L10n.t("Ataskaitos", "Reports", "Отчёты"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .documentShare($document)
    }

    // MARK: - Spreadsheet export

    /// Each export is permission-gated, rate-limited and written to the audit
    /// journal — a table of clients and money leaving the device is an event the
    /// studio must be able to account for.
    private var exportCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Eksportas į lentelę", "Spreadsheet export", "Выгрузка в таблицу"))

            Text(L10n.t(
                "Failas atsidarys Excel ar „Numbers“. Kur jį siųsti — sprendžiate jūs, programėlė pati nieko nesiunčia. Kiekvienas eksportas įrašomas į veiksmų žurnalą.", "The file opens in Excel or Numbers. You choose where it goes — the app sends nothing by itself. Every export is written to the journal.", "Файл откроется в Excel или «Таблицах». Куда его отправить — решаете вы, приложение ничего не отправляет само. Каждая выгрузка попадает в журнал действий."
            ))
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                spacing: 10
            ) {
                ForEach(AppStore.ReportKind.allCases, id: \.self) { kind in
                    Button {
                        export(kind)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: kind.symbol)
                                .font(.system(size: 15))
                                .foregroundStyle(Theme.accent)
                            Text(kind.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 70, alignment: .topLeading)
                        .padding(12)
                        .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(L10n.t("Eksportuoti: \(kind.title)", "Export: \(kind.title)", "Выгрузить: \(kind.title)"))
                }
            }
        }
        .brandCard()
    }

    private func export(_ kind: AppStore.ReportKind) {
        do {
            document = ShareableDocument(url: try store.exportReport(kind))
            withAnimation { exportError = nil }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                exportError = error.localizedDescription
            }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    private var revenueCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: L10n.t("Pajamos", "Revenue", "Выручка"))

            HStack(spacing: 0) {
                StatBlock(caption: L10n.t("Šiandien", "Today", "Сегодня"), value: Formatters.money(store.todayRevenue), tint: Theme.accent)
                Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                    .padding(.horizontal, 12)
                StatBlock(caption: L10n.t("Savaitė", "Week", "Неделя"), value: Formatters.money(store.revenueThisWeek))
                Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                    .padding(.horizontal, 12)
                StatBlock(caption: L10n.t("Mėnuo", "Month", "Месяц"), value: Formatters.money(store.revenueThisMonth))
            }
        }
        .brandCard(padding: 16)
    }

    private var ordersCard: some View {
        let count = monthJobs.count
        let revenue = monthJobs.reduce(0) { $0 + $1.total }
        let average = count > 0 ? revenue / count : 0

        return HStack(spacing: 0) {
            StatBlock(caption: L10n.t("Atiduota per mėnesį", "Handed over this month", "Выдано за месяц"), value: "\(count)")
            Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                .padding(.horizontal, 12)
            StatBlock(caption: L10n.t("Vidutinis čekis", "Average ticket", "Средний чек"), value: Formatters.money(average), tint: Theme.accent)
        }
        .brandCard(padding: 16)
    }

    private var debtsCard: some View {
        let debts = store.debtJobs

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Skolos", "Debts", "Долги"), trailing: Formatters.money(store.totalDebt))

            if debts.isEmpty {
                Text(L10n.t("Visi užsakymai apmokėti.", "All orders are paid.", "Все заказы оплачены."))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                ForEach(debts) { job in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(job.vehicle) · \(job.customerName)")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Text(job.service)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(Formatters.money(store.dueAmount(job)))
                            .font(.system(size: 14, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.warning)
                    }
                    .padding(.vertical, 5)
                }
            }
        }
        .brandCard()
    }

    private var teamCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Komanda", "Team", "Команда"), trailing: L10n.t("savaitė", "week", "неделя"))

            ForEach(store.masters) { member in
                let hours = store.shiftSeconds(for: member.id, period: .week)
                let done = store.jobs.filter {
                    $0.assignedTo == member.fullName
                        && $0.status == .done
                        && ($0.completedAt ?? $0.end) >= (Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date())
                }.count

                HStack(spacing: 12) {
                    Text(member.initials)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Theme.surfaceElevated, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(member.fullName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(L10n.t("Našumas: \(done) užsakymų", "Output: \(done) orders", "Выработка: \(done) заказов"))
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Text(Formatters.duration(seconds: hours))
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                }
                .padding(.vertical, 5)
            }
        }
        .brandCard()
    }

    private var topServicesCard: some View {
        let top = store.topServices(limit: 5)
        let maxRevenue = max(top.map(\.revenue).max() ?? 1, 1)

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Populiariausios paslaugos", "Top services", "Топ услуг"))

            if top.isEmpty {
                Text(L10n.t("Baigtų užsakymų dar nėra.", "No completed orders yet.", "Пока нет завершённых заказов."))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                ForEach(Array(top.enumerated()), id: \.element.name) { index, item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(index + 1). \(item.name)")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text(Formatters.money(item.revenue))
                                .font(.system(size: 13, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.accent)
                        }
                        HStack(spacing: 8) {
                            BrandProgressBar(value: Double(item.revenue) / Double(maxRevenue), height: 5)
                            Text("\(item.count)")
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.textTertiary)
                                .frame(width: 26, alignment: .trailing)
                        }
                    }
                    .padding(.vertical, 5)
                }
            }
        }
        .brandCard()
    }
}
