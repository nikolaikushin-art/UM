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
    @State private var isShowingNotifications: Bool = false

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
                            Button {
                                router.select(.orders)
                            } label: {
                                HeaderChip(systemImage: "calendar", text: Formatters.headerDate(Date()), tint: Theme.accent)
                            }
                            .buttonStyle(.pressable)
                            .accessibilityHint(L10n.t("Atidaro grafiką", "Opens the schedule", "Открывает график"))
                        }
                        // Same height as the other tabs' header line: cancel the
                        // stack spacing after the (zero-height) scroll anchor.
                        .padding(.top, -14)

                        if search.trimmingCharacters(in: .whitespaces).count >= 2 && role.runsFrontDesk {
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
                    .readablePageWidth(isWideLayout ? 1100 : 720)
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
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(store.isOnShift ? Theme.accent : Theme.textSecondary)
                    Text(store.isOnShift
                         ? Formatters.duration(seconds: store.shiftSeconds)
                         : L10n.t("Pažymėkite, kad pradėtumėte laiko apskaitą", "Clock in to start tracking time", "Отметьтесь, чтобы начать учёт времени"))
                        .font(.system(size: store.isOnShift ? 28 : 13, weight: store.isOnShift ? .bold : .regular, design: .rounded))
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
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.warning)
                Text(L10n.t("Baigiasi sandėlyje", "Running low in stock", "Заканчивается на складе"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("\(store.lowStockItems.count)")
                    .font(.system(size: 14, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.warning)
            }
            Text(store.lowStockItems.prefix(3).map(\.name).joined(separator: " · "))
                .font(.system(size: 12))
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
                .font(.system(size: 15))
                .foregroundStyle(Theme.textTertiary)
            TextField(L10n.t("Valst. numeris, telefonas ar vardas…", "Plate, phone or name…", "Госномер, телефон или имя…"), text: $search)
                .keyboardType(.default)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.characters)
                .font(.system(size: 16))
                .foregroundStyle(Theme.textPrimary)
            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textTertiary)
                }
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
                                .font(.system(size: 15))
                                .foregroundStyle(Theme.accent)
                                .frame(width: 40, height: 40)
                                .background(Theme.surfaceElevated, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(hit.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                Text(hit.subtitle)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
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
        let inStudio = today.filter { $0.status.isInStudio && $0.status != .ready }.count
        let ready = today.filter { $0.status == .ready }.count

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
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(caption)
                .font(.system(size: 11))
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
                        .font(.system(size: 15, weight: .semibold))
                    Text(L10n.t("Užklausos", "Leads", "Заявки"))
                        .font(.system(size: 15, weight: .bold))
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
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                ForEach(callbacks) { lead in
                    HStack(spacing: 12) {
                        Image(systemName: "phone.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.warning)
                            .frame(width: 36, height: 36)
                            .background(Theme.surfaceElevated, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lead.fullName)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(lead.serviceName.isEmpty ? lead.phone : "\(lead.serviceName) · \(lead.phone)")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if let callbackAt = lead.callbackAt {
                            Text(Formatters.time(callbackAt))
                                .font(.system(size: 13, weight: .semibold))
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
            counterChip(value: store.todayJobs.filter { $0.status.isInStudio }.count, caption: L10n.t("Studijoje", "In studio", "В студии"), tint: Theme.accent)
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
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Theme.surfaceElevated, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(member.fullName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(member.role.title)
                            .font(.system(size: 11))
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
                                .font(.system(size: 12, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.accent)
                        }
                    } else if state.workedToday {
                        Text(L10n.t("Pamaina uždaryta", "Shift closed", "Смена закрыта"))
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textTertiary)
                    } else {
                        Text(L10n.t("Neatvyko", "Absent", "Не пришёл"))
                            .font(.system(size: 12, weight: .semibold))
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
                    .font(.system(size: 13))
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
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
        .brandCard()
    }
}
