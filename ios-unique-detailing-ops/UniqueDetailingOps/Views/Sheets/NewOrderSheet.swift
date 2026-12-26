import SwiftUI

/// Creates a booking: client (existing or quick new), their car (existing or
/// quick new), a service from the price list (price, duration and checklist
/// prefill), bay, time and master. Booking and order are the same object.
struct NewOrderSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var preselectedCustomerID: UUID?
    /// A free bay tapped on Apžvalga: book it, starting at the next half hour.
    var preselectedBayID: String? = nil

    // Client
    @State private var selectedCustomerID: UUID?
    @State private var isNewClient: Bool = false
    @State private var newClientName: String = ""
    @State private var newClientPhone: String = ""

    // Vehicle
    @State private var selectedVehicleID: UUID?
    @State private var isNewVehicle: Bool = false
    @State private var newVehicleModel: String = ""
    @State private var newVehiclePlate: String = ""

    // Service & schedule
    @State private var selectedService: ServiceItem?
    @State private var bay: String = ""
    @State private var start: Date = Date()
    @State private var durationHours: Double = 2
    @State private var priceText: String = ""
    @State private var assignedTo: String = ""
    @State private var promoCode: String = ""
    @State private var skipOffer: Bool = false
    @State private var notes: String = ""
    /// Manual discount in percent, with a reason (replaces any offer).
    @State private var discountPercentText: String = ""
    @State private var discountReason: String = ""
    @State private var isPickingService: Bool = false

    private var bookingPrice: Int {
        Formatters.parseMoney(priceText).map { max($0, 0) } ?? selectedService?.price ?? 0
    }
    private var clientVisits: Int {
        let phone = isNewClient ? newClientPhone : (activeCustomerID.flatMap { store.customer(id: $0)?.phone } ?? "")
        return Pricing.clientVisits(jobs: store.jobs, clientID: activeCustomerID, phone: phone)
    }
    private var suggestedOffer: OfferMatch? {
        guard let service = selectedService else { return nil }
        return Pricing.applicableOffers(store.offers, service: service.name, date: start, clientVisits: clientVisits, price: bookingPrice, code: promoCode).first
    }

    /// Clients whose personal data was erased are not offered for new bookings.
    private var customerChoices: [Customer] {
        store.customers.filter { !AppStore.isErasedClient($0) }.sorted { $0.fullName < $1.fullName }
    }

    private var vehicleChoices: [Vehicle] {
        guard let customerID = activeCustomerID else { return [] }
        return store.vehicles(for: customerID)
    }

    private var activeCustomerID: UUID? {
        isNewClient ? nil : (preselectedCustomerID ?? selectedCustomerID)
    }

    private var bayOption: BayOption? { store.bookableBays.first { $0.id == bay } }
    private var bayClash: [Job] {
        bayOption.map { Zones.bayConflicts(store.jobs, bayID: $0.id, start: start, end: start.addingTimeInterval(durationHours * 3600)) } ?? []
    }

    private var manualPercent: Int {
        min(max(Int(discountPercentText.trimmingCharacters(in: .whitespaces)) ?? 0, 0), 100)
    }

    private var manualDiscount: Int {
        Int((Double(bookingPrice) * Double(manualPercent) / 100).rounded())
    }

    /// Same rules as the order card: a reason is required, the desk may give up to the limit.
    private var manualDiscountError: Pricing.DiscountBlock? {
        guard manualPercent > 0 else { return nil }
        var probe = Job(vehicle: "", plate: "", customerName: "", customerPhone: "", service: "", bay: 0, start: Date(), end: Date(),
                        price: bookingPrice, status: .scheduled, assetName: "", assignedTo: "", steps: [])
        probe.discount = 0
        return Pricing.manualDiscountBlock(job: probe, amount: manualDiscount, reason: discountReason, role: store.role)
    }

    private var canSave: Bool {
        guard bayOption != nil, bayClash.isEmpty, manualDiscountError == nil else { return false }
        if isNewClient {
            return !newClientName.trimmingCharacters(in: .whitespaces).isEmpty
                && !newVehicleModel.trimmingCharacters(in: .whitespaces).isEmpty
        }
        guard activeCustomerID != nil else { return false }
        return !vehicleChoices.isEmpty || !newVehicleModel.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        clientCard
                        vehicleCard
                        serviceCard
                        scheduleCard
                        priceCard
                        BookingOfferPicker(suggestion: suggestedOffer, visits: clientVisits, code: $promoCode, skip: $skipOffer)
                        if store.role.canSeeMoney && store.can(.paymentsCreate) {
                            discountCard
                        }
                        notesCard
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(title: L10n.t("Sukurti rezervaciją", "Create booking", "Создать запись"), systemImage: "plus.circle.fill", isEnabled: canSave) {
                        save()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Nauja rezervacija", "New booking", "Новая запись"))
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
        .onAppear(perform: setup)
        // A bay of another zone (here or in the schedule) keeps the service in that zone.
        .onChange(of: bay) { _, _ in keepServiceInZone() }
    }

    // MARK: - Cards

    private var clientCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Klientas", "Client", "Клиент"))

            if preselectedCustomerID != nil && !isNewClient {
                if let customer = store.customer(id: preselectedCustomerID!) {
                    selectedRow(symbol: "person.fill", title: customer.fullName, subtitle: customer.phone)
                }
            } else {
                Toggle(isOn: $isNewClient.animation(.easeInOut(duration: 0.2))) {
                    Text(L10n.t("Naujas klientas", "New client", "Новый клиент"))
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .tint(Theme.accent)

                if isNewClient {
                    inputField(title: L10n.t("Vardas", "Name", "Имя"), text: $newClientName, placeholder: L10n.t("Jonas Petraitis", "Jonas Petraitis", "Иван Петров"))
                    inputField(title: L10n.t("Telefonas", "Phone", "Телефон"), text: $newClientPhone, placeholder: "+370 600 00000", keyboard: .phonePad)
                } else {
                    Picker(L10n.t("Klientas", "Client", "Клиент"), selection: $selectedCustomerID) {
                        Text(L10n.t("Pasirinkite klientą", "Select a client", "Выберите клиента")).tag(UUID?.none)
                        ForEach(customerChoices) { customer in
                            Text(customer.phone.isEmpty ? customer.fullName : "\(customer.fullName) · \(customer.phone)").tag(UUID?.some(customer.id))
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .brandCard()
    }

    private var vehicleCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Automobilis", "Car", "Автомобиль"))

            if !isNewClient && !vehicleChoices.isEmpty {
                Toggle(isOn: $isNewVehicle.animation(.easeInOut(duration: 0.2))) {
                    Text(L10n.t("Kitas automobilis", "Another car", "Другое авто"))
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .tint(Theme.accent)

                if !isNewVehicle {
                    Picker(L10n.t("Automobilis", "Car", "Автомобиль"), selection: $selectedVehicleID) {
                        ForEach(vehicleChoices) { vehicle in
                            Text("\(vehicle.model) · \(Vehicle.hasPlate(vehicle.plate) ? vehicle.plate : L10n.t("be numerio", "no plate", "без номера"))")
                                .tag(UUID?.some(vehicle.id))
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if isNewClient || isNewVehicle || vehicleChoices.isEmpty {
                inputField(title: L10n.t("Markė ir modelis", "Make and model", "Марка и модель"), text: $newVehicleModel, placeholder: "BMW X5")
                inputField(title: L10n.t("Valst. numeris (galima vėliau)", "Plate (can be added later)", "Госномер (можно позже)"), text: $newVehiclePlate, placeholder: L10n.t("ABC 123", "ABC 123", "А123ВС78"), autocapitalize: true)
            }
        }
        .brandCard()
    }

    /// The zone of the chosen bay: the booking goes zone → service → bay.
    private var bookingZoneID: String {
        store.bookableBays.first { $0.id == bay }?.zoneId ?? store.bookableBays.first?.zoneId ?? ""
    }

    private var bookingZones: [(id: String, name: String)] {
        var seen: [(id: String, name: String)] = []
        for option in store.bookableBays where !seen.contains(where: { $0.id == option.zoneId }) {
            seen.append((option.zoneId, option.zoneName))
        }
        return seen
    }

    private var zoneServices: [ServiceItem] {
        Zones.services(store.services, inZone: bookingZoneID, zones: store.zones)
    }

    /// Choosing a zone picks its first bay and, if needed, a service of that zone.
    private func chooseZone(_ zoneID: String) {
        guard zoneID != bookingZoneID, let first = store.bookableBays.first(where: { $0.zoneId == zoneID }) else { return }
        bay = first.id
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func keepServiceInZone() {
        let offered = zoneServices
        if let current = selectedService, offered.contains(where: { $0.id == current.id }) { return }
        if let first = offered.first { selectService(first) }
    }

    private var serviceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Paslauga", "Service", "Услуга"))

            // 1. Zone, 2. service of that zone (3. bay below, in the schedule).
            if bookingZones.count > 1 {
                if bookingZones.count <= 4 {
                    Picker(L10n.t("Zona", "Zone", "Зона"), selection: Binding(get: { bookingZoneID }, set: { chooseZone($0) })) {
                        ForEach(bookingZones, id: \.id) { zone in
                            Text(zone.name).tag(zone.id)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("booking.zone")
                } else {
                    Picker(L10n.t("Zona", "Zone", "Зона"), selection: Binding(get: { bookingZoneID }, set: { chooseZone($0) })) {
                        ForEach(bookingZones, id: \.id) { zone in
                            Text(zone.name).tag(zone.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.accent)
                    .accessibilityIdentifier("booking.zone")
                }
            }

            // One row; tapping opens the whole price list to scroll up and down.
            Button {
                isPickingService = true
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selectedService?.name ?? L10n.t("Pasirinkite paslaugą", "Choose a service", "Выберите услугу"))
                            .font(.app(size: 15, weight: .semibold))
                            .foregroundStyle(selectedService == nil ? Theme.accent : Theme.textPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                        if let service = selectedService, store.role.canSeeMoney {
                            Text(Formatters.money(service.price))
                                .font(.app(size: 13))
                                .foregroundStyle(Theme.textSecondary)
                                .monospacedDigit()
                        }
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.app(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
            }
            .buttonStyle(.pressable)
            .accessibilityIdentifier("booking.service")
            .sheet(isPresented: $isPickingService) {
                ServicePickerSheet(selected: selectedService?.id, services: zoneServices) { service in
                    selectService(service)
                    isPickingService = false
                }
            }

            if let service = selectedService {
                Text(L10n.t("Kontroliniame sąraše etapų: \(service.steps.count) · \(Formatters.duration(seconds: Int(service.hours * 3600)))", "\(service.steps.count) steps in the checklist · \(Formatters.duration(seconds: Int(service.hours * 3600)))", "\(service.steps.count) этапов в чек-листе · \(Formatters.duration(seconds: Int(service.hours * 3600)))"))
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textTertiary)
            } else {
                Text(L10n.t("Pasirinkite paslaugą — kaina ir trukmė įsirašys automatiškai.", "Choose a service — price and duration fill in automatically.", "Выберите услугу — цена и длительность подставятся сами."))
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .brandCard()
    }

    private var discountCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: L10n.t("Nuolaida", "Discount", "Скидка"))
            HStack(spacing: 10) {
                TextField("0", text: $discountPercentText)
                    .keyboardType(.numberPad)
                    .font(.app(size: 17, weight: .semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 14)
                    .frame(width: 96, height: 46)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                    .accessibilityIdentifier("booking.discountPercent")
                    .onChange(of: discountPercentText) { _, value in
                        let digits = String(value.filter(\.isNumber).prefix(3))
                        if digits != value { discountPercentText = digits }
                    }
                Text("%")
                    .font(.app(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                if manualPercent > 0 {
                    Text("−\(Formatters.money(manualDiscount))")
                        .font(.app(size: 15, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.accent)
                }
            }
            if manualPercent > 0 {
                TextField(L10n.t("Priežastis (privaloma)", "Reason (required)", "Причина (обязательно)"), text: $discountReason)
                    .font(.app(size: 15))
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                    .accessibilityIdentifier("booking.discountReason")
                if let error = manualDiscountError {
                    Text(error.localizedDescription)
                        .font(.app(size: 12))
                        .foregroundStyle(Theme.accent)
                } else {
                    Text(L10n.t("Rankinė nuolaida pakeičia akciją.", "A manual discount replaces the offer.", "Ручная скидка заменяет акцию."))
                        .font(.app(size: 12))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Pastabos", "Notes", "Заметки"))
            TextField(L10n.t("Pvz. klientas atveš 9:00, svarbūs ratlankiai", "E.g. client drops off at 9:00, wheels matter", "Напр. клиент привезёт в 9:00, важны диски"), text: $notes, axis: .vertical)
                .lineLimit(2...5)
                .font(.app(size: 15))
                .padding(12)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                .accessibilityIdentifier("booking.notes")
        }
        .brandCard()
    }

    private var scheduleCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: L10n.t("Grafikas", "Schedule", "Расписание"))

            if store.bookableBays.isEmpty {
                Text(L10n.t("Nėra aktyvių boksų — juos pridėkite: Studija → Zonos ir boksai.", "No active bays — add them in Studio → Zones and bays.", "Нет активных боксов — добавьте их: Студия → Зоны и боксы."))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.accent)
            } else {
                ZoneBayPicker(options: store.bookableBays, selection: $bay, labelledRows: true, showZone: false)
            }

            if let clash = bayClash.first, let bayOption {
                Text(L10n.t(
                    "\(bayOption.label) tuo metu užimtas: \(clash.vehicle) \(clash.timeRangeText). Pasirinkite kitą laiką ar boksą.",
                    "\(bayOption.label) is taken then: \(clash.vehicle) \(clash.timeRangeText). Pick another time or bay.",
                    "\(bayOption.label) в это время занят: \(clash.vehicle) \(clash.timeRangeText). Выберите другое время или бокс."
                ))
                .font(.app(size: 13))
                .foregroundStyle(Theme.accent)
            }

            DatePicker(L10n.t("Pradžia", "Start", "Начало"), selection: $start)
                .datePickerStyle(.compact)
                .font(.app(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .tint(Theme.accent)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L10n.t("Trukmė", "Duration", "Длительность"))
                        .font(.app(size: 14))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(Formatters.duration(seconds: Int(durationHours * 3600)))
                        .font(.app(size: 14, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                }
                // No `step:` — on current iOS a stepped slider draws a tick for
                // every step (66 dots for 6–72 h). The value is rounded instead.
                Slider(
                    value: Binding(
                        get: { durationHours },
                        set: { value in
                            let step = Zones.durationStep(zoneID: bookingZoneID)
                            durationHours = Zones.clampDuration((value / step).rounded() * step, zoneID: bookingZoneID)
                        }
                    ),
                    in: Zones.durationRange(zoneID: bookingZoneID)
                ) {
                    Text(L10n.t("Trukmė", "Duration", "Длительность"))
                } minimumValueLabel: {
                    Text("\(Int(Zones.durationRange(zoneID: bookingZoneID).lowerBound.rounded(.down)))")
                        .font(.app(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                } maximumValueLabel: {
                    Text("\(Int(Zones.durationRange(zoneID: bookingZoneID).upperBound))")
                        .font(.app(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                }
                .tint(Theme.accent)
                // Switching zone (e.g. to Klijavimas) pulls the length into that zone's range.
                .onChange(of: bookingZoneID) { _, zone in
                    durationHours = Zones.clampDuration(durationHours, zoneID: zone)
                }
            }

            HStack {
                Text(L10n.t("Meistras", "Technician", "Мастер"))
                    .font(.app(size: 14))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Picker(L10n.t("Meistras", "Technician", "Мастер"), selection: $assignedTo) {
                    ForEach(store.assignableStaff) { member in
                        Text(member.fullName).tag(member.fullName)
                    }
                }
                .pickerStyle(.menu)
                // A name stays on one line ("Administratorius" wrapped). A menu
                // picker's label ignores lineLimit, so it keeps its natural width.
                .fixedSize()
                .tint(Theme.accent)
            }
        }
        .brandCard()
    }

    private var priceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Kaina", "Price", "Стоимость"))
            HStack(spacing: 8) {
                TextField(Formatters.moneyInput(selectedService?.price ?? 0), text: $priceText)
                    .keyboardType(.decimalPad)
                    .font(.app(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(height: 52)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                Text(Formatters.currencySymbol)
                    .font(.app(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 28)
            }
        }
        .brandCard()
    }

    // MARK: - Helpers

    private func setup() {
        assignedTo = store.assignableStaff.first?.fullName ?? ""
        if let preselectedBayID, store.bookableBays.contains(where: { $0.id == preselectedBayID }) {
            bay = preselectedBayID
            let now = Date()
            let minute = Calendar.current.component(.minute, from: now)
            let base = Calendar.current.date(bySetting: .second, value: 0, of: now) ?? now
            start = Calendar.current.date(byAdding: .minute, value: (minute < 30 ? 30 : 60) - minute, to: base) ?? now
        }
        if bay.isEmpty { bay = store.bookableBays.first?.id ?? "" }
        if let preselectedCustomerID, let customer = store.customer(id: preselectedCustomerID) {
            selectedCustomerID = preselectedCustomerID
            selectedVehicleID = store.vehicles(for: preselectedCustomerID).first?.id
            _ = customer
        } else {
            selectedCustomerID = customerChoices.first?.id
            selectedVehicleID = customerChoices.first.map { store.vehicles(for: $0.id).first?.id } ?? nil
        }
        if let firstService = zoneServices.first ?? store.services.first {
            selectService(firstService)
        }
    }

    private func selectService(_ service: ServiceItem) {
        selectedService = service
        priceText = Formatters.moneyInput(service.price)
        durationHours = Zones.clampDuration(
            service.hours,
            zoneID: Zones.serviceZoneID(service, zones: store.zones) ?? bookingZoneID
        )
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func selectedRow(symbol: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.app(size: 14))
                .foregroundStyle(Theme.accent)
                .frame(width: 38, height: 38)
                .background(Theme.surfaceElevated, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.app(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(subtitle)
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
    }

    private func inputField(
        title: String,
        text: Binding<String>,
        placeholder: String,
        keyboard: UIKeyboardType = .default,
        autocapitalize: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.app(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(autocapitalize ? .characters : .words)
                .font(.app(size: 16))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
        }
    }

    // MARK: - Save

    private func save() {
        guard canSave else { return }

        // Resolve or create the client.
        let customer: Customer
        if isNewClient {
            customer = store.findOrCreateCustomer(
                name: newClientName.trimmingCharacters(in: .whitespaces),
                phone: newClientPhone.trimmingCharacters(in: .whitespaces)
            )
        } else if let customerID = activeCustomerID, let existing = store.customer(id: customerID) {
            customer = existing
        } else {
            return
        }

        // Resolve or create the car.
        var vehicle: Vehicle?
        if !isNewClient && !isNewVehicle, let vehicleID = selectedVehicleID {
            vehicle = store.vehicle(id: vehicleID)
        } else {
            let model = newVehicleModel.trimmingCharacters(in: .whitespaces)
            if !model.isEmpty {
                vehicle = store.vehicles(for: customer.id).first {
                    $0.model.localizedCaseInsensitiveCompare(model) == .orderedSame
                } ?? store.addVehicle(Vehicle(
                    customerID: customer.id,
                    model: model,
                    plate: newVehiclePlate.trimmingCharacters(in: .whitespaces).uppercased()
                ))
            }
        }

        let service = selectedService
        let price = bookingPrice
        let offer = skipOffer ? nil : suggestedOffer
        var job = Job(
            vehicle: vehicle?.model ?? newVehicleModel,
            plate: vehicle?.plate ?? newVehiclePlate.trimmingCharacters(in: .whitespaces).uppercased(),
            customerName: customer.fullName,
            customerPhone: customer.phone,
            service: service?.name ?? L10n.t("Studijos paslauga", "Studio service", "Услуга студии"),
            bay: bayOption?.number ?? 1,
            bayId: bayOption?.id,
            start: start,
            end: start.addingTimeInterval(durationHours * 3600),
            price: price,
            status: .scheduled,
            assetName: vehicleAsset(for: vehicle?.model ?? newVehicleModel),
            assignedTo: assignedTo,
            steps: (service?.steps ?? []).map { ChecklistStep(title: $0) },
            clientID: customer.id,
            vehicleID: vehicle?.id
        )
        if manualPercent > 0 {
            // A manual discount replaces the offer (one discount per order).
            job.discount = manualDiscount
            job.discountReason = String(discountReason.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        } else if let offer {
            job.discount = offer.discount
            job.offerId = offer.offer.id
            job.offerName = offer.offer.name
        }
        job.notes = String(notes.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000))
        store.addJob(job)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

// MARK: - Lead conversion

/// Books a lead in two taps: date, bay, master. The lead becomes a client,
/// their car and an order — no double data entry.
struct ConvertLeadSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let lead: Lead

    @State private var start: Date = Date()
    @State private var bay: String = ""
    @State private var master: String = ""
    @State private var promoCode: String = ""
    @State private var skipOffer: Bool = false

    private var leadVisits: Int { Pricing.clientVisits(jobs: store.jobs, clientID: nil, phone: lead.phone) }
    private var suggestedOffer: OfferMatch? {
        guard let service = store.services.first(where: { $0.name == lead.serviceName }) else { return nil }
        return Pricing.applicableOffers(store.offers, service: service.name, date: start, clientVisits: leadVisits, price: service.price, code: promoCode).first
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Užklausa", "Lead", "Заявка"))
                            selectedRow(symbol: "person.fill", title: lead.fullName, subtitle: lead.phone)
                            if !lead.vehicleModel.isEmpty || !lead.serviceName.isEmpty {
                                HStack(spacing: 8) {
                                    if !lead.vehicleModel.isEmpty {
                                        chip(lead.vehicleModel)
                                    }
                                    if !lead.serviceName.isEmpty {
                                        chip(lead.serviceName)
                                    }
                                    Spacer()
                                }
                            }
                        }
                        .brandCard()

                        VStack(alignment: .leading, spacing: 14) {
                            SectionHeader(title: L10n.t("Rezervacija", "Booking", "Запись"))

                            DatePicker(L10n.t("Pradžia", "Start", "Начало"), selection: $start)
                                .datePickerStyle(.compact)
                                .font(.app(size: 14))
                                .foregroundStyle(Theme.textSecondary)
                                .tint(Theme.accent)

                            ZoneBayPicker(options: store.bookableBays, selection: $bay, labelledRows: true)

                            HStack {
                                Text(L10n.t("Meistras", "Technician", "Мастер"))
                                    .font(.app(size: 14))
                                    .foregroundStyle(Theme.textSecondary)
                                Spacer()
                                Picker(L10n.t("Meistras", "Technician", "Мастер"), selection: $master) {
                                    ForEach(store.assignableStaff) { member in
                                        Text(member.fullName).tag(member.fullName)
                                    }
                                }
                                .pickerStyle(.menu)
                                // One line: a menu picker's label ignores lineLimit.
                                .fixedSize()
                                .tint(Theme.accent)
                            }
                        }
                        .brandCard()

                        BookingOfferPicker(suggestion: suggestedOffer, visits: leadVisits, code: $promoCode, skip: $skipOffer)
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                }
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(title: L10n.t("Registruoti", "Book", "Записать"), systemImage: "calendar.badge.plus") {
                        save()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Registruoti klientą", "Book client", "Записать клиента"))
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
        .onAppear {
            master = store.assignableStaff.first?.fullName ?? ""
            if bay.isEmpty { bay = store.bookableBays.first?.id ?? "" }
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.app(size: 12, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.surfaceElevated, in: Capsule())
    }

    private func selectedRow(symbol: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.app(size: 14))
                .foregroundStyle(Theme.accent)
                .frame(width: 38, height: 38)
                .background(Theme.surfaceElevated, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.app(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(subtitle)
                    .font(.app(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
    }

    private func save() {
        guard let option = store.bookableBays.first(where: { $0.id == bay }) ?? store.bookableBays.first else { return }
        store.convertLead(leadID: lead.id, date: start, bay: option, master: master, offer: skipOffer ? nil : suggestedOffer?.offer)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

// MARK: - Add vehicle

/// Adds a car to an existing client.
struct AddVehicleSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let customerID: UUID

    @State private var model: String = ""
    @State private var plate: String = ""
    @State private var year: String = ""
    @State private var color: String = ""

    private var canSave: Bool {
        !model.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Automobilis", "Car", "Автомобиль"))
                            field(title: L10n.t("Markė ir modelis", "Make and model", "Марка и модель"), text: $model, placeholder: "BMW X5")
                            field(title: L10n.t("Valst. numeris", "Plate", "Госномер"), text: $plate, placeholder: L10n.t("ABC 123", "ABC 123", "А123ВС78"), autocapitalize: true)
                            HStack(spacing: 10) {
                                field(title: L10n.t("Metai", "Year", "Год"), text: $year, placeholder: "2022", keyboard: .numberPad)
                                field(title: L10n.t("Spalva", "Colour", "Цвет"), text: $color, placeholder: L10n.t("Juoda", "Black", "Чёрный"))
                            }
                        }
                        .brandCard()
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                }
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(title: L10n.t("Pridėti automobilį", "Add car", "Добавить авто"), systemImage: "car.fill", isEnabled: canSave) {
                        save()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Naujas automobilis", "New car", "Новый автомобиль"))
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

    private func field(
        title: String,
        text: Binding<String>,
        placeholder: String,
        keyboard: UIKeyboardType = .default,
        autocapitalize: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.app(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(autocapitalize ? .characters : .words)
                .font(.app(size: 16))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
        }
    }

    private func save() {
        store.addVehicle(Vehicle(
            customerID: customerID,
            model: model.trimmingCharacters(in: .whitespaces),
            plate: plate.trimmingCharacters(in: .whitespaces).uppercased(),
            year: year.trimmingCharacters(in: .whitespaces),
            color: color.trimmingCharacters(in: .whitespaces)
        ))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}


/// The whole price list as a vertical list: name, duration and price.
struct ServicePickerSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let selected: UUID?
    /// The services offered in the chosen zone (all when nil).
    var services: [ServiceItem]? = nil
    let onPick: (ServiceItem) -> Void
    @State private var query: String = ""

    private var offered: [ServiceItem] {
        let all = services ?? store.services
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? all : all.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List(offered) { service in
                Button {
                    onPick(service)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(service.name)
                                .font(.app(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(Formatters.duration(seconds: Int(service.hours * 3600)))
                                .font(.app(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer(minLength: 8)
                        if store.role.canSeeMoney {
                            Text(Formatters.money(service.price))
                                .font(.app(size: 14, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.textPrimary)
                        }
                        if service.id == selected {
                            Image(systemName: "checkmark")
                                .font(.app(size: 14, weight: .bold))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .listRowBackground(Theme.surface)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas.ignoresSafeArea())
            .searchable(text: $query, prompt: L10n.t("Ieškoti paslaugos", "Search services", "Поиск услуги"))
            .navigationTitle(L10n.t("Paslauga", "Service", "Услуга"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t("Uždaryti", "Close", "Закрыть")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
