import SwiftUI

/// Clients section: instant search over the client base plus incoming leads in
/// the same list. One tap converts a lead into a client + vehicle + order.
struct ClientsView: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    @Environment(\.isWideLayout) private var isWideLayout

    @State private var segment: Segment = .clients
    @State private var search: String = ""
    @State private var isAddingLead: Bool = false
    @State private var isAddingClient: Bool = false
    @State private var isShowingNotifications: Bool = false

    private enum Segment: String, CaseIterable, Identifiable {
        case clients
        case leads

        var id: String { rawValue }

        var title: String {
            switch self {
            case .clients: return L10n.t("Klientai", "Clients", "Клиенты")
            case .leads: return L10n.t("Užklausos", "Leads", "Заявки")
            }
        }
    }

    private var filteredClients: [Customer] {
        let query = search.trimmingCharacters(in: .whitespaces)
        let visible = store.customers.filter { !AppStore.isErasedClient($0) }
        guard !query.isEmpty else { return visible.sorted { $0.fullName < $1.fullName } }
        return visible.filter { customer in
            customer.fullName.localizedStandardContains(query)
                || customer.phone.localizedStandardContains(query)
                || store.vehicles(for: customer.id).contains { $0.plate.localizedStandardContains(query) || $0.model.localizedStandardContains(query) }
        }
        .sorted { $0.fullName < $1.fullName }
    }

    private var filteredLeads: [Lead] {
        let query = search.trimmingCharacters(in: .whitespaces)
        let open = store.leads.sorted { $0.createdAt > $1.createdAt }
        guard !query.isEmpty else { return open }
        return open.filter {
            $0.fullName.localizedStandardContains(query)
                || $0.phone.localizedStandardContains(query)
                || $0.serviceName.localizedStandardContains(query)
        }
    }

    var body: some View {
        @Bindable var router = router

        return NavigationStack(path: $router.clientsPath) {
            ZStack {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            TopAnchor()

                            if segment == .clients, search.trimmingCharacters(in: .whitespaces).isEmpty {
                                WinBackCard()
                            }

                            // Two columns on a tablet: the client base is the longest
                            // list in the app and a single narrow strip wastes half
                            // the screen.
                            LazyVGrid(
                                columns: isWideLayout
                                    ? [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                                    : [GridItem(.flexible())],
                                spacing: 12
                            ) {
                                switch segment {
                                case .clients:
                                    ForEach(filteredClients) { customer in
                                        NavigationLink(value: NavRoute.client(customer.id)) {
                                            ClientRow(customer: customer, vehicles: store.vehicles(for: customer.id))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                case .leads:
                                    ForEach(filteredLeads) { lead in
                                        LeadRow(lead: lead)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, Theme.gutter)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                        .scrollPageWidth(isWideLayout ? 1100 : 720)
                    }
                    .onChange(of: router.scrollSignal) { _, _ in
                        guard router.selection == .clients else { return }
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo(TabRouter.topAnchor, anchor: .top)
                        }
                    }
                }

            }
            .background(Theme.canvas)
            // Inset rather than overlay: the button's real height (which grows with
            // the system text size) is added to the list's scroll inset, so the last
            // client is always reachable instead of sitting under the button.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // Each segment's own action: a new lead, or a client added by hand.
                if store.can(.clientsCreate) {
                    PrimaryActionButton(
                        title: segment == .leads ? L10n.t("Nauja užklausa", "New lead", "Новая заявка") : L10n.t("Naujas klientas", "New client", "Новый клиент"),
                        systemImage: "plus"
                    ) {
                        if segment == .leads { isAddingLead = true } else { isAddingClient = true }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity)
                    .background {
                        LinearGradient(
                            colors: [Theme.canvas.opacity(0), Theme.canvas.opacity(0.95), Theme.canvas],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .allowsHitTesting(false)
                    }
                }
            }
            // Section title with alerts and quick add on one line; no wordmark.
            .safeAreaInset(edge: .top, spacing: 0) {
                TabHeader(isShowingNotifications: $isShowingNotifications, onAdd: { isAddingLead = true }) {
                    segmentToggle
                }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
                    .background(Theme.canvas)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: NavRoute.self) { route in
                destination(route)
            }
            .sheet(isPresented: $isAddingLead) {
                AddLeadSheet()
            }
            .sheet(isPresented: $isAddingClient) {
                ClientEditSheet { id in router.push(.client(id)) }
            }
            .sheet(isPresented: $isShowingNotifications) {
                NotificationsSheet()
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: NavRoute) -> some View {
        switch route {
        case .job(let jobID):
            JobDetailView(jobID: jobID)
        case .client(let customerID):
            ClientDetailView(customerID: customerID)
        }
    }

    private var segmentToggle: some View {
        HStack(spacing: 6) {
            ForEach(Segment.allCases) { option in
                let count = option == .clients ? store.customers.filter { !AppStore.isErasedClient($0) }.count : store.openLeads.count
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        segment = option
                    }
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    // Never wraps: the label keeps its natural width next to
                    // the header capsule even on a 375-pt iPhone in Lithuanian.
                    HStack(spacing: 5) {
                        Text(option.title)
                            .lineLimit(1)
                            .fixedSize()
                        Text("\(count)")
                            .font(.app(size: 12, weight: .bold))
                            .monospacedDigit()
                            .opacity(0.75)
                    }
                    .font(.app(size: 13, weight: .semibold))
                    .foregroundStyle(segment == option ? .white : Theme.textSecondary)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(segment == option ? Theme.accent : Theme.surface, in: Capsule())
                    .overlay {
                        if segment != option {
                            Capsule().strokeBorder(Theme.divider, lineWidth: 1)
                        }
                    }
                }
                .buttonStyle(.pressable)
            }
        }
        .fixedSize()
    }
}

// MARK: - Rows

/// Client row: name, phone, cars and an outstanding-balance flag.
struct ClientRow: View {
    @Environment(AppStore.self) private var store
    let customer: Customer
    let vehicles: [Vehicle]

    var body: some View {
        HStack(spacing: 12) {
            Text(customer.initials)
                .font(.app(size: 14, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 44, height: 44)
                .background(Theme.surfaceElevated, in: Circle())
                .overlay {
                    Circle().strokeBorder(Theme.divider, lineWidth: 1)
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(customer.fullName)
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(customer.phone)
                    .font(.app(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                if !vehicles.isEmpty {
                    Text(vehicles.map { $0.plate.isEmpty ? $0.model : $0.plate }.joined(separator: " · "))
                        .font(.app(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            let balance = store.clientBalance(customer.id)
            if balance > 0 {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Formatters.money(balance))
                        .font(.app(size: 13, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.warning)
                    Text(L10n.t("skola", "debt", "долг"))
                        .font(.app(size: 10))
                        .foregroundStyle(Theme.textTertiary)
                }
            }

            Image(systemName: "chevron.right")
                .font(.app(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
        }
        .brandCard()
    }
}

/// Lead row with its callback time and one-tap "Book" action.
struct LeadRow: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    let lead: Lead

    @State private var isBooking: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: lead.source.symbol)
                    .font(.app(size: 14))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 40, height: 40)
                    .background(Theme.surfaceElevated, in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(lead.fullName)
                        .font(.app(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    HStack(spacing: 6) {
                        Text(lead.phone)
                            .font(.app(size: 12))
                            .monospacedDigit()
                        Text("·")
                            .foregroundStyle(Theme.textTertiary)
                        Text(lead.source.title)
                            .font(.app(size: 12))
                    }
                    .foregroundStyle(Theme.textSecondary)
                }

                Spacer(minLength: 4)

                if let callbackAt = lead.callbackAt {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Formatters.time(callbackAt))
                            .font(.app(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.warning)
                        Text(L10n.t("perskambinti", "call back", "перезвон"))
                            .font(.app(size: 10))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }

            if !lead.serviceName.isEmpty || !lead.vehicleModel.isEmpty {
                HStack(spacing: 8) {
                    if !lead.vehicleModel.isEmpty {
                        chip(text: lead.vehicleModel)
                    }
                    if !lead.serviceName.isEmpty {
                        chip(text: lead.serviceName)
                    }
                    Spacer()
                }
            }

            if !lead.note.isEmpty {
                Text(lead.note)
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textTertiary)
            }

            HStack(spacing: 10) {
                Link(destination: URL(string: "tel://\(lead.phone.filter { $0.isNumber || $0 == "+" })")!) {
                    HStack(spacing: 7) {
                        Image(systemName: "phone.fill")
                            .font(.app(size: 13, weight: .semibold))
                        Text(L10n.t("Skambinti", "Call", "Позвонить"))
                            .font(.app(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: 22))
                }

                Button {
                    isBooking = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "calendar.badge.plus")
                            .font(.app(size: 13, weight: .semibold))
                        Text(L10n.t("Registruoti", "Book", "Записать"))
                            .font(.app(size: 14, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Theme.accent, in: .rect(cornerRadius: 22))
                }
                .buttonStyle(.pressable)
            }
        }
        .brandCard()
        .sheet(isPresented: $isBooking) {
            ConvertLeadSheet(lead: lead)
        }
    }

    private func chip(text: String) -> some View {
        Text(text)
            .font(.app(size: 12, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.surfaceElevated, in: Capsule())
    }
}

// MARK: - Client detail

/// The client card: contacts, their cars (each with its service history) and
/// the balance. Everything about a person lives here, not in separate modules.
struct ClientDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router

    let customerID: UUID

    @State private var isAddingVehicle: Bool = false
    @State private var isCreatingOrder: Bool = false
    @State private var exportPayload: ExportPayload?
    @State private var isConfirmingAnonymize: Bool = false
    @State private var isConfirmingDelete: Bool = false
    @State private var ordersBlockingDelete: Int = 0
    @State private var isEditing: Bool = false
    @Environment(\.dismiss) private var dismiss

    private var customer: Customer? { store.customer(id: customerID) }

    var body: some View {
        Group {
            if let customer {
                ScrollView {
                    VStack(spacing: 14) {
                        header(customer)
                        contactsCard(customer)
                        ClientValueCard(jobs: store.jobs(forCustomer: customer.id))
                        vehiclesCard(customer)
                        historyCard(customer)
                        if !customer.note.isEmpty {
                            noteCard(customer)
                        }
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 12)
                    .padding(.bottom, 40)
                    .scrollPageWidth(720)
                }
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(title: L10n.t("Nauja rezervacija", "New booking", "Новая запись"), systemImage: "plus", isEnabled: !store.vehicles(for: customerID).isEmpty) {
                        isCreatingOrder = true
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 10)
                    .padding(.bottom, 6)
                    .background(
                        LinearGradient(
                            colors: [Theme.canvas.opacity(0), Theme.canvas.opacity(0.96), Theme.canvas],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .ignoresSafeArea()
                    )
                }
            } else {
                EmptyStateView(
                    systemImage: "person.crop.circle.badge.questionmark",
                    title: L10n.t("Klientas nerastas", "Client not found", "Клиент не найден"),
                    message: L10n.t("Galbūt jis buvo pašalintas.", "It may have been deleted.", "Возможно, он был удалён.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.can(.clientsUpdate), customer != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Redaguoti", "Edit", "Изменить")) { isEditing = true }
                }
            }
            if store.can(.dataExport) || store.can(.dataPurge) {
                ToolbarItem(placement: .topBarTrailing) {
                    dataMenu
                }
            }
        }
        .sheet(isPresented: $isEditing) {
            if let customer { ClientEditSheet(customer: customer) }
        }
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(isPresented: $isAddingVehicle) {
            AddVehicleSheet(customerID: customerID)
        }
        .sheet(isPresented: $isCreatingOrder) {
            NewOrderSheet(preselectedCustomerID: customerID)
        }
        .sheet(item: $exportPayload) { payload in
            ExportPreviewSheet(payload: payload)
        }
        .confirmationDialog(
            L10n.t("Pašalinti klientą?", "Delete the client?", "Удалить клиента?"),
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button(L10n.t("Pašalinti", "Delete", "Удалить"), role: .destructive) {
                if store.deleteCustomer(id: customerID) == .deleted {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    dismiss()
                }
            }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) {}
        } message: {
            Text(L10n.t("Klientas ir jo automobiliai bus pašalinti visam laikui.", "The client and their cars will be removed permanently.", "Клиент и его автомобили будут удалены навсегда."))
        }
        .confirmationDialog(
            L10n.t("Klientas turi užsakymų: \(ordersBlockingDelete)", "The client has \(ordersBlockingDelete) orders", "У клиента заказов: \(ordersBlockingDelete)"),
            isPresented: $isConfirmingAnonymize,
            titleVisibility: .visible
        ) {
            Button(L10n.t("Ištrinti asmens duomenis", "Erase personal data", "Стереть персональные данные"), role: .destructive) {
                store.anonymizeCustomer(id: customerID)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                dismiss()
            }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) {}
        } message: {
            Text(L10n.t("Užsakymai ir mokėjimai pagal apskaitos taisykles saugomi 10 metų, todėl jų ištrinti negalima. Vardas, telefonas, el. paštas, numeriai ir parašas bus ištrinti visam laikui, o klientas dings iš sąrašo.", "Orders and payments must be kept for 10 years for accounting, so they can't be deleted. The name, phone, e-mail, plates and signature will be erased permanently and the client leaves the list.", "Заказы и платежи по правилам бухучёта хранятся 10 лет, поэтому их удалить нельзя. Имя, телефон, почта, номера и подпись будут стёрты навсегда, а клиент исчезнет из списка."))
        }
    }

    /// Data subject requests, right where the client's data lives.
    private var dataMenu: some View {
        Menu {
            if store.can(.dataExport) {
                Button {
                    let json = store.exportClientJSON(customerID: customerID)
                    guard !json.isEmpty else { return }
                    exportPayload = ExportPayload(
                        title: L10n.t("Kliento duomenys", "Client data", "Данные клиента"),
                        fileName: "client-\(customerID.uuidString.prefix(8)).json",
                        text: json
                    )
                } label: {
                    Label(L10n.t("Eksportuoti duomenis", "Export data", "Выгрузить данные"), systemImage: "square.and.arrow.up")
                }
            }
            if store.can(.dataPurge) {
                Button(role: .destructive) {
                    let orders = store.jobs.filter { $0.clientID == customerID }.count
                    if orders == 0 {
                        isConfirmingDelete = true
                    } else {
                        // Orders are bookkeeping: the personal data goes, the orders stay.
                        ordersBlockingDelete = orders
                        isConfirmingAnonymize = true
                    }
                } label: {
                    Label(L10n.t("Pašalinti klientą", "Delete client", "Удалить клиента"), systemImage: "trash")
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.app(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 34, height: 34)
                .background(Theme.surface, in: Circle())
                // Visual size unchanged; the hit area grows to Apple's 44pt floor.
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel(L10n.t("Veiksmai su duomenimis", "Data actions", "Действия с данными"))
    }

    private func header(_ customer: Customer) -> some View {
        HStack(spacing: 14) {
            Text(customer.initials)
                .font(.app(size: 20, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 60, height: 60)
                .background(Theme.surfaceElevated, in: Circle())
                .overlay {
                    Circle().strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1.5)
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(customer.fullName)
                    .font(.app(size: 20, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(L10n.t("Klientas nuo \(Formatters.longDate(customer.createdAt))", "Client since \(Formatters.longDate(customer.createdAt))", "Клиент с \(Formatters.longDate(customer.createdAt))"))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                AccentRule(width: 30)
            }
            Spacer()
        }
        .padding(.vertical, 6)
    }

    private func contactsCard(_ customer: Customer) -> some View {
        let balance = store.clientBalance(customer.id)

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Kontaktai", "Contacts", "Контакты"))

            Link(destination: URL(string: "tel://\(customer.phone.filter { $0.isNumber || $0 == "+" })")!) {
                contactRow(symbol: "phone", title: L10n.t("Telefonas", "Phone", "Телефон"), value: customer.phone, tint: Theme.accent)
            }
            Divider().background(Theme.divider)
            if !customer.email.isEmpty, let mail = URL(string: "mailto:\(customer.email.trimmingCharacters(in: .whitespaces))") {
                Link(destination: mail) {
                    contactRow(symbol: "envelope", title: "E-mail", value: customer.email, tint: Theme.accent)
                }
                Divider().background(Theme.divider)
            }
            contactRow(symbol: "eurosign", title: L10n.t("Balansas", "Balance", "Баланс"), value: balance > 0 ? Formatters.money(balance) : L10n.t("Skolų nėra", "No debts", "Нет долгов"), tint: balance > 0 ? Theme.warning : Theme.success)
            Divider().background(Theme.divider)
            // Call or message the client from this phone: SMS, WhatsApp, Viber, Telegram.
            ContactActions(
                name: customer.fullName,
                phone: customer.phone,
                vehicle: store.vehicles(for: customer.id).first?.model ?? "",
                suggested: [.blank, .reminder, .carReady]
            )
        }
        .brandCard()
    }

    private func contactRow(symbol: String, title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.app(size: 13))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 22)
            Text(title)
                .font(.app(size: 13))
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value)
                .font(.app(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .padding(.vertical, 4)
    }

    private func vehiclesCard(_ customer: Customer) -> some View {
        let cars = store.vehicles(for: customer.id)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(title: L10n.t("Automobiliai", "Cars", "Автомобили"), trailing: "\(cars.count)")
                Button {
                    isAddingVehicle = true
                } label: {
                    Image(systemName: "plus")
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 30, height: 30)
                        .background(Theme.surfaceElevated, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(L10n.t("Pridėti automobilį", "Add car", "Добавить автомобиль"))
            }

            if cars.isEmpty {
                Text(L10n.t("Automobilių dar nepridėta.", "No cars added yet.", "Автомобили ещё не добавлены."))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                ForEach(cars) { vehicle in
                    VehicleCard(vehicle: vehicle)
                }
            }
        }
        .brandCard()
    }

    private func historyCard(_ customer: Customer) -> some View {
        let history = store.jobs(forCustomer: customer.id)

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Užsakymų istorija", "Order history", "История заказов"), trailing: "\(history.count)")

            if history.isEmpty {
                Text(L10n.t("Užsakymų dar nebuvo.", "No orders yet.", "Заказов пока не было."))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                ForEach(Array(history.enumerated()), id: \.element.id) { index, job in
                    Button {
                        router.push(.job(job.id))
                    } label: {
                        historyRow(job)
                    }
                    .buttonStyle(.pressable)
                    if index < history.count - 1 {
                        Divider().background(Theme.divider)
                    }
                }
            }
        }
        .brandCard()
    }

    private func historyRow(_ job: Job) -> some View {
        HStack(spacing: 12) {
            VehicleThumbnail(assetName: job.assetName, width: 44, height: 44, cornerRadius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(job.service)
                    .font(.app(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text("\(Formatters.longDate(job.start)) · \(job.vehicle)")
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                StatusBadge(status: job.status, compact: true)
                if store.role.canSeeMoney {
                    Text(Formatters.money(job.total))
                        .font(.app(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func noteCard(_ customer: Customer) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: L10n.t("Pastabos", "Notes", "Заметки"))
            Text(customer.note)
                .font(.app(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .brandCard()
    }
}

/// One car of a client with its plate and its own service history count.
struct VehicleCard: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    let vehicle: Vehicle

    var body: some View {
        Button {
            router.select(.orders)
        } label: {
            HStack(spacing: 12) {
                VehicleThumbnail(assetName: vehicle.assetName, width: 56, height: 56, cornerRadius: 12)

                VStack(alignment: .leading, spacing: 3) {
                    Text(vehicle.displayTitle)
                        .font(.app(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    HStack(spacing: 8) {
                        if !vehicle.plate.isEmpty {
                            Text(vehicle.plate)
                                .font(.app(size: 12, weight: .medium))
                                .monospaced()
                        }
                        if !vehicle.color.isEmpty {
                            Text(vehicle.color)
                                .font(.app(size: 12))
                        }
                        Text(L10n.t("· užsakymų: \(store.jobs(forVehicle: vehicle.id).count)", "· \(store.jobs(forVehicle: vehicle.id).count) orders", "· \(store.jobs(forVehicle: vehicle.id).count) заказов"))
                            .font(.app(size: 12))
                    }
                    .foregroundStyle(Theme.textSecondary)
                }

                Spacer()
                Image(systemName: "chevron.right")
                    .font(.app(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(10)
            .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
        }
        .buttonStyle(.pressable)
    }
}
