import SwiftUI

/// "Today" — the first screen, different for every role. The master sees the
/// shift and their cars, the front desk sees the search bar and counters, the
/// manager sees money and the state of the studio at a glance.
struct TodayView: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    @Environment(\.isWideLayout) private var isWideLayout

    @State private var search: String = ""
    @State private var isCreating: Bool = false
    /// Set when a free bay on Apžvalga is tapped: the booking opens for that bay.
    @State private var bookingBay: BookBay?

    struct BookBay: Identifiable { let id: String }
    @State private var isShowingNotifications: Bool = false
    /// Apžvalga (the workshop floor) always opens first; the day dashboard is one tap away.
    @State private var homeView: HomeView = .overview

    enum HomeView: Hashable { case overview, day }

    private var role: StaffRole { store.role }
    private var canSeeMoney: Bool { role.canSeeMoney }

    private var searchHits: [SearchHit] { store.search(search) }

    var body: some View {
        @Bindable var router = router

        return NavigationStack(path: $router.todayPath) {
            Group {
                ScrollView {
                    VStack(spacing: 14) {
                        TopAnchor()

                        // The date (tap: the schedule) with alerts and quick add on
                        // one line — no wordmark, no repeated title.
                        TabHeader(isShowingNotifications: $isShowingNotifications, onAdd: role.runsFrontDesk ? { isCreating = true } : nil) {
                            HStack(spacing: 12) {
                                homeToggle
                                    .frame(maxWidth: 240)
                                if isWideLayout {
                                    Button {
                                        router.select(.orders)
                                    } label: {
                                        HeaderChip(systemImage: "calendar", text: Formatters.headerDate(Date()), tint: Theme.accent)
                                    }
                                    .buttonStyle(.pressable)
                                    .accessibilityHint(L10n.t("Atidaro grafiką", "Opens the schedule", "Открывает график"))
                                }
                            }
                        }
                        // Same height as the other tabs' header line: cancel the
                        // stack spacing after the (zero-height) scroll anchor.
                        .padding(.top, -14)

                        if homeView == .overview, let zoneID = router.zoneFocus, Zones.activeZones(store.zones).contains(where: { $0.id == zoneID }) {
                            ZoneDashboardView(
                                zoneID: zoneID,
                                onOpenJob: { jobID in router.push(.job(jobID)) },
                                onBook: store.can(.ordersCreate) ? { bayID in bookingBay = BookBay(id: bayID) } : nil
                            )
                        } else if homeView == .overview {
                            WorkshopBoardView(
                                onOpenJob: { jobID in router.push(.job(jobID)) },
                                onBook: store.can(.ordersCreate) ? { bayID in bookingBay = BookBay(id: bayID) } : nil
                            )
                        } else if search.trimmingCharacters(in: .whitespaces).count >= 2 && role.runsFrontDesk {
                            searchResults
                        } else {
                            switch role {
                            case .master: masterContent
                            case .reception: receptionContent
                            case .manager: managerContent
                            }
                        }
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                    .scrollPageWidth(isWideLayout ? 1100 : 720)
                }
                .senisClearance()
                .scrollDismissesKeyboard(.interactively)
            }
            // Canvas as a background, not a stack child: a child that ignores the
            // safe area grows the stack past the screen and the bottom inset is
            // then measured against the wrong height.
            .background(Theme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: NavRoute.self) { route in
                destination(route)
            }
            .sheet(isPresented: $isCreating) {
                NewOrderSheet()
            }
            // Home Screen quick action "New order".
            .onChange(of: router.wantsNewOrder, initial: true) { _, wants in
                guard wants else { return }
                router.wantsNewOrder = false
                if store.role.runsFrontDesk { isCreating = true }
            }
            // A zone switch at the bottom always shows that zone's floor (Apžvalga).
            .onChange(of: router.zoneFocus) { _, zone in
                if zone != nil, homeView != .overview { homeView = .overview }
            }
            .sheet(item: $bookingBay) { item in
                NewOrderSheet(preselectedBayID: item.id)
            }
            .sheet(isPresented: $isShowingNotifications) {
                NotificationsSheet()
            }
        }
    }

    private var homeToggle: some View {
        Picker(L10n.t("Pradžios rodinys", "Home view", "Вид главной"), selection: $homeView.animation(.easeInOut(duration: 0.2))) {
            Text(L10n.t("Apžvalga", "Overview", "Обзор")).tag(HomeView.overview)
            Text(canSeeMoney ? L10n.t("Pajamos", "Revenue", "Выручка") : L10n.t("Šiandien", "Today", "Сегодня")).tag(HomeView.day)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("home.view")
        .tint(Theme.surfaceElevated)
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

    // MARK: - Master

    @ViewBuilder
    private var masterContent: some View {
        if isWideLayout {
            // A tablet is wide enough to show the shift and the cars side by side,
            // so the master never scrolls past dead space to reach their work.
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 14) {
                    shiftCard
                    if !store.lowStockItems.isEmpty {
                        lowStockCard
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)

                myJobsCard
                    .frame(maxWidth: .infinity, alignment: .top)
            }
        } else {
            shiftCard

            if !store.lowStockItems.isEmpty {
                lowStockCard
            }

            myJobsCard
        }
    }

    private var shiftCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.isOnShift ? L10n.t("Pamainoje", "On shift", "На смене") : L10n.t("Pamaina nepradėta", "Shift not started", "Смена не начата"))
                        .font(.app(size: 15, weight: .semibold))
                        .foregroundStyle(store.isOnShift ? Theme.accent : Theme.textSecondary)
                    Text(store.isOnShift
                         ? Formatters.duration(seconds: store.shiftSeconds)
                         : L10n.t("Pažymėkite, kad pradėtumėte laiko apskaitą", "Clock in to start tracking time", "Отметьтесь, чтобы начать учёт времени"))
                        .font(.app(size: store.isOnShift ? 28 : 13, weight: store.isOnShift ? .bold : .regular, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(store.isOnShift ? Theme.textPrimary : Theme.textTertiary)
                        .contentTransition(.numericText())
                }
                Spacer()
                if store.isOnShift {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 10, height: 10)
                        .overlay {
                            Circle()
                                .stroke(Theme.accent.opacity(0.35), lineWidth: 8)
                        }
                }
            }

            PrimaryActionButton(
                title: store.isOnShift ? L10n.t("Baigti pamainą", "End shift", "Завершить смену") : L10n.t("Pradėti pamainą", "Start shift", "Начать смену"),
                systemImage: store.isOnShift ? "stop.circle.fill" : "play.circle.fill",
                tint: store.isOnShift ? Theme.surfaceElevated : Theme.accent
            ) {
                if store.isOnShift {
                    store.endShift()
                } else {
                    store.startShift()
                }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
        }
        .brandCard(padding: 16)
    }

    private var lowStockCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.app(size: 14))
                    .foregroundStyle(Theme.warning)
                Text(L10n.t("Baigiasi sandėlyje", "Running low in stock", "Заканчивается на складе"))
                    .font(.app(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("\(store.lowStockItems.count)")
                    .font(.app(size: 14, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.warning)
            }
            Text(store.lowStockItems.prefix(3).map(\.name).joined(separator: " · "))
                .font(.app(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .brandCard()
    }

    private var myJobsCard: some View {
        let myJobs = store.todayJobs.filter { $0.assignedTo == store.account?.fullName }
        let finished = store.completedToday(for: store.account?.fullName ?? "")

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: L10n.t("Mano automobiliai šiandien", "My cars today", "Мои машины сегодня"),
                trailing: L10n.t("Baigta: \(finished.count)", "\(finished.count) done", "\(finished.count) завершено")
            )

            if myJobs.isEmpty {
                EmptyStateView(
                    systemImage: "car",
                    title: L10n.t("Automobilių nėra", "No cars", "Машин нет"),
                    message: L10n.t("Šiandien jums nieko nepaskirta.", "Nothing is assigned to you today.", "На сегодня вам ничего не назначено.")
                )
            } else {
                ForEach(myJobs) { job in
                    Button {
                        router.push(.job(job.id))
                    } label: {
                        JobCard(job: job, showsPrice: false)
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
    }

    // MARK: - Reception

    private var receptionContent: some View {
        VStack(spacing: 14) {
            if isWideLayout {
                // Everything the front desk acts on sits in one column beside the
                // day's orders, so neither side runs dry while the other scrolls.
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 14) {
                        frontDeskCard
                        receptionCounters
                        quickActions
                        callbacksCard
                        if !store.lowStockItems.isEmpty {
                            lowStockCard
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)

                    todayOrdersCard(showsMoney: true)
                        .frame(maxWidth: .infinity, alignment: .top)
                }
            } else {
                frontDeskCard
                receptionCounters
                quickActions
                todayOrdersCard(showsMoney: true)
                callbacksCard
                if !store.lowStockItems.isEmpty {
                    lowStockCard
                }
            }
        }
    }

    private var frontDeskCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Prie stalo", "Front desk", "За стойкой"))
            searchField
        }
        .brandCard()
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.app(size: 15))
                .foregroundStyle(Theme.textTertiary)
            TextField(L10n.t("Valst. numeris, telefonas ar vardas…", "Plate, phone or name…", "Госномер, телефон или имя…"), text: $search)
                .keyboardType(.default)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.characters)
                .font(.app(size: 16))
                .foregroundStyle(Theme.textPrimary)
            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.app(size: 15))
                        .foregroundStyle(Theme.textTertiary)
                }
                .accessibilityLabel(L10n.t("Išvalyti paiešką", "Clear search", "Очистить поиск"))
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 50)
        .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.controlRadius)
                .strokeBorder(Theme.divider, lineWidth: 1)
        }
    }

    private var searchResults: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Rasta", "Found", "Найдено"), trailing: "\(searchHits.count)")

            if searchHits.isEmpty {
                EmptyStateView(
                    systemImage: "magnifyingglass",
                    title: L10n.t("Nieko nerasta", "Nothing found", "Ничего не найдено"),
                    message: L10n.t("Ieškoma pagal valstybinius numerius, klientus ir užsakymus.", "Search covers plates, clients and orders.", "Поиск идёт по госномерам, клиентам и заказам.")
                )
            } else {
                ForEach(searchHits) { hit in
                    Button {
                        search = ""
                        switch hit.kind {
                        case .job(let jobID):
                            router.push(.job(jobID))
                        case .customer(let customerID):
                            router.push(.client(customerID))
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: hit.symbol)
                                .font(.app(size: 15))
                                .foregroundStyle(Theme.accent)
                                .frame(width: 40, height: 40)
                                .background(Theme.surfaceElevated, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(hit.title)
                                    .font(.app(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                Text(hit.subtitle)
                                    .font(.app(size: 12))
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.app(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .brandCard()
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
    }

    private var receptionCounters: some View {
        let today = store.todayJobs
        let scheduled = today.filter { $0.status == .scheduled }.count
        // Cars stay in the studio across days: count every car inside, not only today's bookings.
        let inStudio = store.jobsInStudio.filter { $0.status != .ready }.count
        let ready = store.readyJobs.count

        return HStack(spacing: 10) {
            counterChip(value: scheduled, caption: L10n.t("Užregistruoti", "Booked", "Записаны"), tint: Theme.success)
            counterChip(value: inStudio, caption: L10n.t("Studijoje", "In studio", "В студии"), tint: Theme.accent)
            counterChip(value: ready, caption: L10n.t("Paruošti", "Ready", "Готовы"), tint: Theme.success)
            counterChip(value: store.debtJobs.count, caption: L10n.t("Skolos", "Debts", "Долги"), tint: Theme.warning)
        }
    }

    private func counterChip(value: Int, caption: String, tint: Color) -> some View {
        VStack(spacing: 3) {
            Text("\(value)")
                .font(.app(size: 22, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(caption)
                .font(.app(size: 11))
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Theme.surface, in: .rect(cornerRadius: Theme.cardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .strokeBorder(Theme.divider, lineWidth: 1)
        }
    }

    private var quickActions: some View {
        HStack(spacing: 10) {
            PrimaryActionButton(title: L10n.t("Nauja rezervacija", "New booking", "Новая запись"), systemImage: "plus") {
                isCreating = true
            }
            Button {
                router.select(.clients)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "person.2.fill")
                        .font(.app(size: 15, weight: .semibold))
                    Text(L10n.t("Užklausos", "Leads", "Заявки"))
                        .font(.app(size: 15, weight: .bold))
                }
                .foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: 27))
            }
            .buttonStyle(.pressable)
        }
    }

    private func todayOrdersCard(showsMoney: Bool) -> some View {
        let today = store.todayJobs

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: L10n.t("Dienos užsakymai", "Today's orders", "Заказы дня"),
                trailing: "\(today.count)"
            )

            if today.isEmpty {
                EmptyStateView(
                    systemImage: "calendar",
                    title: L10n.t("Įrašų nėra", "No records", "Записей нет"),
                    message: L10n.t("Šiandien studija laisva.", "The studio is free today.", "Сегодня студия свободна.")
                )
            } else {
                ForEach(today) { job in
                    Button {
                        router.push(.job(job.id))
                    } label: {
                        JobCard(job: job, showsPrice: showsMoney)
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
    }

    private var callbacksCard: some View {
        let callbacks = store.leadsAwaitingCallback

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Perskambinti", "Call back", "Перезвонить"), trailing: "\(callbacks.count)")

            if callbacks.isEmpty {
                Text(L10n.t("Užklausų, kurioms reikia skambučio, nėra.", "No leads waiting for a call.", "Заявок, требующих звонка, нет."))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                ForEach(callbacks) { lead in
                    HStack(spacing: 12) {
                        Image(systemName: "phone.fill")
                            .font(.app(size: 14))
                            .foregroundStyle(Theme.warning)
                            .frame(width: 36, height: 36)
                            .background(Theme.surfaceElevated, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lead.fullName)
                                .font(.app(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(lead.serviceName.isEmpty ? lead.phone : "\(lead.serviceName) · \(lead.phone)")
                                .font(.app(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if let callbackAt = lead.callbackAt {
                            Text(Formatters.time(callbackAt))
                                .font(.app(size: 13, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.warning)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .brandCard()
    }

    // MARK: - Manager

    private var managerContent: some View {
        VStack(spacing: 14) {
            if isWideLayout {
                // The whole summary lives in the left column and the day's work in
                // the right one. Keeping money and counters full-width above the
                // split made the left column run out of content halfway down while
                // the order list kept going — a tall band of dead space.
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 14) {
                        moneyCard
                        managerCounters
                        teamOnShiftCard
                        debtsCard
                        callbacksCard
                        if !store.lowStockItems.isEmpty {
                            lowStockCard
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)

                    todayOrdersCard(showsMoney: true)
                        .frame(maxWidth: .infinity, alignment: .top)
                }
            } else {
                moneyCard
                managerCounters
                teamOnShiftCard
                debtsCard
                todayOrdersCard(showsMoney: true)
                callbacksCard
                if !store.lowStockItems.isEmpty {
                    lowStockCard
                }
            }
        }
    }

    private var moneyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: L10n.t("Pajamos", "Revenue", "Выручка"))

            HStack(spacing: 0) {
                StatBlock(caption: L10n.t("Priimta", "Received", "Принято"), value: Formatters.money(store.todayRevenue), tint: Theme.accent)
                Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                    .padding(.horizontal, 12)
                StatBlock(caption: L10n.t("Skolos", "Debts", "Долги"), value: Formatters.money(store.totalDebt), tint: Theme.warning)
            }

            Divider().background(Theme.divider)

            HStack(spacing: 0) {
                StatBlock(caption: L10n.t("Savaitė", "Week", "Неделя"), value: Formatters.money(store.revenueThisWeek))
                Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                    .padding(.horizontal, 12)
                StatBlock(caption: L10n.t("Mėnuo", "Month", "Месяц"), value: Formatters.money(store.revenueThisMonth))
            }
        }
        .brandCard(padding: 16)
    }

    private var managerCounters: some View {
        HStack(spacing: 10) {
            counterChip(value: store.jobsInStudio.count, caption: L10n.t("Studijoje", "In studio", "В студии"), tint: Theme.accent)
            counterChip(value: store.readyJobs.count, caption: L10n.t("Paruošti", "Ready", "Готовы"), tint: Theme.success)
            counterChip(value: store.leadsAwaitingCallback.count, caption: L10n.t("Perskambinti", "Call back", "Перезвонить"), tint: Theme.warning)
            counterChip(value: store.lowStockItems.count, caption: L10n.t("Sandėlis", "Stock", "Склад"), tint: store.lowStockItems.isEmpty ? Theme.success : Theme.accent)
        }
    }

    private var teamOnShiftCard: some View {
        let members = store.activeStaff

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Kas pamainoje", "Who's on shift", "Кто на смене"), trailing: L10n.t("\(members.filter { store.shiftState(for: $0).isOnShift }.count) iš \(members.count)", "\(members.filter { store.shiftState(for: $0).isOnShift }.count) of \(members.count)", "\(members.filter { store.shiftState(for: $0).isOnShift }.count) из \(members.count)"))

            ForEach(members) { member in
                let state = store.shiftState(for: member)
                HStack(spacing: 12) {
                    Text(member.initials)
                        .font(.app(size: 12, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Theme.surfaceElevated, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(member.fullName)
                            .font(.app(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(member.role.title)
                            .font(.app(size: 11))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    if state.isOnShift {
                        HStack(spacing: 5) {
                            Circle().fill(Theme.accent).frame(width: 7, height: 7)
                            // Ticks every minute while the person is on shift.
                            TimelineView(.periodic(from: .now, by: 60)) { _ in
                                Text(Formatters.shiftLength(seconds: store.shiftState(for: member).secondsToday))
                            }
                                .font(.app(size: 12, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.accent)
                        }
                    } else if state.workedToday {
                        Text(L10n.t("Pamaina uždaryta", "Shift closed", "Смена закрыта"))
                            .font(.app(size: 12))
                            .foregroundStyle(Theme.textTertiary)
                    } else {
                        Text(L10n.t("Neatvyko", "Absent", "Не пришёл"))
                            .font(.app(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.warning)
                    }
                }
                .padding(.vertical, 5)
            }
        }
        .brandCard()
    }

    private var debtsCard: some View {
        let debts = store.debtJobs

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Neapmokėta", "Unpaid", "Не оплачено"), trailing: Formatters.money(store.totalDebt))

            if debts.isEmpty {
                Text(L10n.t("Skolų nėra — visi užsakymai apmokėti.", "No debts — all orders are paid.", "Долгов нет — все заказы оплачены."))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                ForEach(debts) { job in
                    Button {
                        router.push(.job(job.id))
                    } label: {
                        HStack(spacing: 12) {
                            VehicleThumbnail(assetName: job.assetName, width: 44, height: 44, cornerRadius: 10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(job.vehicle) · \(job.customerName)")
                                    .font(.app(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                Text(job.service)
                                    .font(.app(size: 12))
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(Formatters.money(store.dueAmount(job)))
                                .font(.app(size: 14, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.warning)
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
        .brandCard()
    }
}


/// Apžvalga — the workshop floor: every zone with its bays, the car in each and
/// whether it is free. Built from the synced zones, bays and jobs only, so a zone
/// or bay added in Studio appears here by itself.
struct WorkshopBoardView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.isWideLayout) private var isWideLayout
    let onOpenJob: (UUID) -> Void
    /// Free bays open a booking for that bay (only for people who may book).
    var onBook: ((String) -> Void)? = nil

    private var board: [BoardZone] { Zones.workshopBoard(zones: store.zones, bays: store.bays, jobs: store.jobs) }

    var body: some View {
        let board = board
        let total = board.reduce(0) { $0 + $1.bays.count }
        let busy = board.reduce(0) { $0 + $1.occupied }
        VStack(alignment: .leading, spacing: 12) {
            if total == 0 {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("Zonų dar nėra", "No zones yet", "Зон пока нет"))
                        .font(.app(size: 17, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(L10n.t("Zonas ir boksus administratorius sukuria skiltyje Studija → Zonos ir boksai.", "The administrator creates zones and bays in Studio → Zones and bays.", "Зоны и боксы администратор создаёт в разделе Студия → Зоны и боксы."))
                        .font(.app(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .brandCard(padding: 16)
            } else {
                (Text("\(busy) ").bold().foregroundStyle(Theme.textPrimary)
                 + Text(L10n.t("iš \(total) boksų užimta", "of \(total) bays occupied", "из \(total) боксов занято")))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .monospacedDigit()
                    .accessibilityIdentifier("board.summary")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: isWideLayout ? 300 : 280), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
                    ForEach(board) { row in
                        zoneCard(row)
                    }
                }
            }
        }
        .accessibilityIdentifier("board")
        // An iPad mounted in a zone is a live board: keep its screen on while
        // Apžvalga is showing (sync refreshes it every few seconds).
        .onAppear { if isWideLayout { UIApplication.shared.isIdleTimerDisabled = true } }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func zoneCard(_ row: BoardZone) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: Zones.zoneTitle(row.zone.name), trailing: "\(row.occupied)/\(row.bays.count)")
            if row.bays.isEmpty {
                Text(L10n.t("Boksų nėra.", "No bays.", "Боксов нет."))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) {
                    ForEach(row.bays) { item in
                        bayTile(item)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard(padding: 14)
        .accessibilityIdentifier("board.zone.\(row.zone.id)")
    }

    @ViewBuilder
    private func bayTile(_ item: BoardBay) -> some View {
        let tile = VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Circle().fill(item.job == nil ? Theme.success : Theme.accent).frame(width: 7, height: 7)
                Text(Zones.bayTitle(item.bay.name))
                    .font(.app(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Text(item.job?.vehicle ?? L10n.t("Laisvas", "Free", "Свободен"))
                .font(.app(size: 15, weight: .bold))
                .foregroundStyle(item.job == nil ? Theme.success : Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(item.job == nil
                 ? (Zones.nextBooking(bayID: item.bay.id, jobs: store.jobs).map { L10n.t("Kitas: \(Formatters.time($0.start))", "Next: \(Formatters.time($0.start))", "Следующий: \(Formatters.time($0.start))") } ?? L10n.t("Šiandien laisva", "Free all day", "Свободен весь день"))
                 : item.more > 0 ? L10n.t("Užimtas · +\(item.more)", "Occupied · +\(item.more)", "Занят · +\(item.more)") : L10n.t("Užimtas", "Occupied", "Занят"))
                .font(.app(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(item.job == nil ? Theme.surfaceElevated : Theme.accent.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(item.job == nil ? Theme.divider : Theme.accent.opacity(0.45), lineWidth: 1)
        )
        if let job = item.job {
            Button { onOpenJob(job.id) } label: { tile }
                .buttonStyle(.pressable)
                .accessibilityIdentifier("board.bay.\(item.bay.id)")
                .accessibilityLabel("\(Zones.bayTitle(item.bay.name)), \(job.vehicle), \(L10n.t("užimtas", "occupied", "занят"))")
        } else if let onBook {
            Button { onBook(item.bay.id) } label: { tile }
                .buttonStyle(.pressable)
                .accessibilityIdentifier("board.bay.\(item.bay.id)")
                .accessibilityLabel("\(Zones.bayTitle(item.bay.name)), \(L10n.t("laisvas, nauja rezervacija", "free, new booking", "свободен, новая запись"))")
        } else {
            tile
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("board.bay.\(item.bay.id)")
        }
    }
}


/// One zone in detail: every bay with the car in it, the client, the service,
/// who is working, when it started and is due, progress and (for roles that
/// see money) the amount — then today's queue for the zone.
struct ZoneDashboardView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.isWideLayout) private var isWideLayout
    let zoneID: String
    let onOpenJob: (UUID) -> Void
    var onBook: ((String) -> Void)? = nil

    var body: some View {
        let board = Zones.workshopBoard(zones: store.zones, bays: store.bays, jobs: store.jobs)
        if let row = board.first(where: { $0.zone.id == zoneID }) {
            let queue = Zones.zoneQueue(zoneID: zoneID, bays: store.bays, jobs: store.jobs)
            let ready = row.bays.compactMap(\.job).filter { $0.status == .ready }.count
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Zones.zoneTitle(row.zone.name))
                        .font(.app(size: 26, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer()
                    Text(L10n.t("\(row.occupied) iš \(row.bays.count) užimta", "\(row.occupied) of \(row.bays.count) occupied", "\(row.occupied) из \(row.bays.count) занято"))
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()
                }
                HStack(spacing: 8) {
                    stat("\(row.occupied)", L10n.t("Viduje", "Inside", "Внутри"), Theme.accent)
                    stat("\(ready)", L10n.t("Paruošti", "Ready", "Готовы"), Theme.success)
                    stat("\(queue.count)", L10n.t("Atvyks šiandien", "Due today", "Приедут сегодня"), Theme.warning)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: isWideLayout ? 320 : 280), spacing: 12, alignment: .top)], spacing: 12) {
                    ForEach(row.bays) { item in
                        bayCard(item)
                    }
                }
                if !queue.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: L10n.t("Eilė šiandien", "Today's queue", "Очередь на сегодня"), trailing: "\(queue.count)")
                        ForEach(queue) { job in
                            Button { onOpenJob(job.id) } label: { queueRow(job) }
                                .buttonStyle(.pressable)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .brandCard(padding: 14)
                }
            }
            .accessibilityIdentifier("zoneDashboard.\(zoneID)")
        }
    }

    private func stat(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.app(size: 22, weight: .bold))
                .foregroundStyle(tint)
                .monospacedDigit()
            Text(label)
                .font(.app(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .brandCard(padding: 0)
    }

    @ViewBuilder
    private func bayCard(_ item: BoardBay) -> some View {
        let content = VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(item.job == nil ? Theme.success : Theme.accent).frame(width: 8, height: 8)
                Text(Zones.bayTitle(item.bay.name))
                    .font(.app(size: 15, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Spacer()
                Text(item.job?.status.title ?? L10n.t("Laisvas", "Free", "Свободен"))
                    .font(.app(size: 12, weight: .semibold))
                    .foregroundStyle(item.job?.status.tint ?? Theme.success)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background((item.job?.status.tint ?? Theme.success).opacity(0.14), in: .capsule)
            }
            if let job = item.job {
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.vehicle)
                        .font(.app(size: 19, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if !job.plate.isEmpty {
                        Text(job.plate)
                            .font(.app(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                line("wrench.and.screwdriver", job.service)
                if store.can(.clientsRead) {
                    line("person", job.customerPhone.isEmpty ? job.customerName : "\(job.customerName) · \(job.customerPhone)")
                }
                line("clock", L10n.t("\(Formatters.time(job.start))–\(Formatters.time(job.end))", "\(Formatters.time(job.start))–\(Formatters.time(job.end))", "\(Formatters.time(job.start))–\(Formatters.time(job.end))"))
                line("person.badge.clock", job.assignedTo.isEmpty ? L10n.t("Meistras nepriskirtas", "No technician yet", "Мастер не назначен") : job.assignedTo)
                if !job.steps.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: Double(job.completedStepCount), total: Double(job.steps.count))
                            .tint(Theme.accent)
                        Text(L10n.t("Etapai: \(job.completedStepCount) iš \(job.steps.count)", "Steps: \(job.completedStepCount) of \(job.steps.count)", "Этапы: \(job.completedStepCount) из \(job.steps.count)"))
                            .font(.app(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                HStack {
                    if item.more > 0 {
                        Text(L10n.t("Dar \(item.more) bokse", "+\(item.more) more in bay", "Ещё \(item.more) в боксе"))
                            .font(.app(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.warning)
                    }
                    Spacer()
                    if store.role.canSeeMoney {
                        Text(Formatters.money(job.total))
                            .font(.app(size: 17, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.textPrimary)
                    }
                }
            } else {
                if let next = Zones.nextBooking(bayID: item.bay.id, jobs: store.jobs) {
                    line("calendar", L10n.t("Kitas: \(Formatters.time(next.start)) · \(next.vehicle)", "Next: \(Formatters.time(next.start)) · \(next.vehicle)", "Следующий: \(Formatters.time(next.start)) · \(next.vehicle)"))
                } else {
                    line("calendar", L10n.t("Šiandien daugiau rezervacijų nėra", "No more bookings today", "Сегодня записей больше нет"))
                }
                if onBook != nil {
                    Text(L10n.t("Paspauskite – nauja rezervacija", "Tap to book", "Нажмите – новая запись"))
                        .font(.app(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.success)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(item.job == nil ? Theme.surface : Theme.accent.opacity(0.08), in: .rect(cornerRadius: Theme.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(item.job == nil ? Theme.divider : Theme.accent.opacity(0.4), lineWidth: 1))

        if let job = item.job {
            Button { onOpenJob(job.id) } label: { content }
                .buttonStyle(.pressable)
                .accessibilityIdentifier("zoneBay.\(item.bay.id)")
        } else if let onBook {
            Button { onBook(item.bay.id) } label: { content }
                .buttonStyle(.pressable)
                .accessibilityIdentifier("zoneBay.\(item.bay.id)")
        } else {
            content.accessibilityIdentifier("zoneBay.\(item.bay.id)")
        }
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.app(size: 13))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 18)
            Text(text)
                .font(.app(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    private func queueRow(_ job: Job) -> some View {
        HStack(spacing: 12) {
            Text(Formatters.time(job.start))
                .font(.app(size: 15, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Theme.accent)
                .frame(width: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(job.vehicle)
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text([job.service, store.can(.clientsRead) ? job.customerName : "", job.assignedTo].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(Zones.placeLabel(zones: store.zones, bays: store.bays, job: job).components(separatedBy: " · ").last ?? "")
                .font(.app(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
        }
        .contentShape(.rect)
    }
}
