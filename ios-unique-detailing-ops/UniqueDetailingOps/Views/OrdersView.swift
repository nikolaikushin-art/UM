import SwiftUI

/// Orders section: the day's queue with lifecycle filters plus the box
/// schedule in the same place. On tablets the list keeps a left column and the
/// selected order opens beside it.
struct OrdersView: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    @Environment(\.isWideLayout) private var isWideLayout

    @State private var filter: OrderFilter = .all
    @State private var displayMode: DisplayMode = .list
    @State private var isCreating: Bool = false
    @State private var pendingDelete: Job?
    @State private var deleteRefused = false
    @State private var isShowingNotifications: Bool = false

    private enum DisplayMode: String, CaseIterable, Identifiable {
        case list
        case schedule

        var id: String { rawValue }

        var title: String {
            switch self {
            case .list: return L10n.t("Sąrašas", "List", "Список")
            case .schedule: return L10n.t("Grafikas", "Schedule", "График")
            }
        }
    }

    private enum OrderFilter: String, CaseIterable, Identifiable {
        case all
        case scheduled
        case inStudio
        case ready
        case done

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return L10n.t("Visi", "All", "Все")
            case .scheduled: return L10n.t("Rezervacijos", "Bookings", "Записи")
            case .inStudio: return L10n.t("Studijoje", "In studio", "В студии")
            case .ready: return L10n.t("Paruošti", "Ready", "Готовы")
            case .done: return L10n.t("Atiduoti", "Handed over", "Выданы")
            }
        }
    }

    private var canSeeMoney: Bool { store.role.canSeeMoney }

    private var visibleJobs: [Job] {
        let jobs = store.todayJobs
        switch filter {
        case .all: return jobs
        case .scheduled: return jobs.filter { $0.status == .scheduled }
        case .inStudio: return jobs.filter { $0.status.isInStudio && $0.status != .ready }
        case .ready: return jobs.filter { $0.status == .ready }
        case .done: return jobs.filter { $0.status == .done }
        }
    }

    var body: some View {
        @Bindable var router = router

        return NavigationStack(path: $router.ordersPath) {
            Group {
                if isWideLayout {
                    splitLayout
                } else {
                    switch displayMode {
                    case .list: queue(isCompact: true)
                    case .schedule:
                        // The List/Schedule switch sits in the header line.
                        ScheduleContentView()
                    }
                }
            }
            .background(Theme.canvas)
            // Section title with alerts and quick add on one line; no wordmark.
            .safeAreaInset(edge: .top, spacing: 0) {
                TabHeader(isShowingNotifications: $isShowingNotifications, onAdd: { isCreating = true }) {
                    if !isWideLayout {
                        modeToggle
                            .frame(maxWidth: 240)
                    } else {
                        HeaderChip(systemImage: "calendar", text: Formatters.headerDate(Date()))
                    }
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
            .confirmationDialog(
                L10n.t("Pašalinti užsakymą? To atšaukti nebus galima.", "Delete the order? This cannot be undone.", "Удалить заказ? Отменить будет нельзя."),
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button(L10n.t("Pašalinti", "Delete", "Удалить"), role: .destructive) {
                    if let job = pendingDelete, store.deleteJob(id: job.id) != nil { deleteRefused = true }
                    pendingDelete = nil
                }
            }
            .alert(L10n.t("Ištrinti negalima", "Can't delete", "Удалить нельзя"), isPresented: $deleteRefused) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(L10n.t("Užsakymas turi mokėjimą arba sąskaitą — pagal apskaitos taisykles jo ištrinti negalima. Jei mokėjimas klaidingas, pirmiau jį grąžinkite; išrašytos sąskaitos lieka visada.", "This order has a payment or an invoice, so accounting rules don't allow deleting it. If the payment was a mistake, refund it first; issued invoices always stay.", "У заказа есть оплата или счёт — по правилам бухучёта его удалить нельзя. Если оплата ошибочная, сначала оформите возврат; выписанные счета остаются всегда."))
            }
            .sheet(isPresented: $isCreating) {
                NewOrderSheet()
            }
            .sheet(isPresented: $isShowingNotifications) {
                NotificationsSheet()
            }
        }
        .onAppear(perform: syncWidePanelSelection)
        .onChange(of: isWideLayout) { _, _ in syncWidePanelSelection() }
        .onChange(of: visibleJobs.map(\.id)) { _, _ in syncWidePanelSelection() }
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

    // MARK: - Layouts

    /// Tablet: queue on the left, the open order working alongside it on the right.
    private var splitLayout: some View {
        GeometryReader { proxy in
            let columnWidth = min(max(proxy.size.width * 0.34, 330), 430)

            HStack(spacing: 0) {
                queue(isCompact: false)
                    .frame(width: columnWidth)

                Rectangle()
                    .fill(Theme.divider)
                    .frame(width: 1)
                    .frame(maxHeight: .infinity)

                Group {
                    if let jobID = router.taskSelection, store.job(id: jobID) != nil {
                        JobDetailView(jobID: jobID, isEmbedded: true)
                            .id(jobID)
                    } else {
                        EmptyStateView(
                            systemImage: "hand.tap",
                            title: L10n.t("Pasirinkite užsakymą", "Select an order", "Выберите заказ"),
                            message: L10n.t("Atidarykite užsakymą kairėje, kad valdytumėte etapus, medžiagas, mokėjimą ir atidavimą.", "Open an order on the left to manage steps, materials, payment and handover.", "Откройте заказ слева, чтобы вести этапы, материалы, оплату и выдачу.")
                        )
                        .frame(maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func queue(isCompact: Bool) -> some View {
        ZStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        TopAnchor()

                        summaryHeader
                            .padding(.bottom, 2)

                        filterBar

                        if visibleJobs.isEmpty {
                            EmptyStateView(
                                systemImage: "car.2",
                                title: L10n.t("Užsakymų nėra", "No orders", "Заказов нет"),
                                message: L10n.t("Šiandien šiame filtre užsakymų nėra.", "No orders in this filter today.", "На сегодня в этом фильтре заказов нет.")
                            )
                        } else {
                            ForEach(visibleJobs) { job in
                                Button {
                                    open(job)
                                } label: {
                                    JobCard(job: job, showsPrice: canSeeMoney)
                                        .overlay {
                                            if !isCompact && router.taskSelection == job.id {
                                                RoundedRectangle(cornerRadius: Theme.cardRadius)
                                                    .strokeBorder(Theme.accent, lineWidth: 1.5)
                                            }
                                        }
                                }
                                .buttonStyle(.pressable)
                                .contextMenu {
                                    if job.status == .scheduled && store.role.runsFrontDesk {
                                        Button {
                                            router.push(.job(job.id))
                                        } label: {
                                            Label(L10n.t("Priimti automobilį", "Check in car", "Принять авто"), systemImage: "car.front.waves.up")
                                        }
                                    }
                                    if job.status.isInStudio, job.status != .ready {
                                        Button {
                                            store.completeWork(jobID: job.id)
                                        } label: {
                                            Label(L10n.t("Darbas baigtas", "Work finished", "Работа завершена"), systemImage: "checkmark.circle")
                                        }
                                    }
                                    if job.status == .ready {
                                        Button {
                                            store.handOver(jobID: job.id, receivedBy: store.account?.fullName ?? "")
                                        } label: {
                                            Label(L10n.t("Atiduoti automobilį", "Hand over car", "Выдать авто"), systemImage: "car.front.waves.down")
                                        }
                                    }
                                    if job.status == .done {
                                        Button {
                                            store.reopenJob(jobID: job.id)
                                        } label: {
                                            Label(L10n.t("Grąžinti į darbą", "Reopen", "Вернуть в работу"), systemImage: "arrow.uturn.backward")
                                        }
                                    }
                                    if store.can(.ordersDelete), Rules.deleteJobBlock(job, payments: store.payments) == nil {
                                        Button(role: .destructive) {
                                            pendingDelete = job
                                        } label: {
                                            Label(L10n.t("Pašalinti", "Delete", "Удалить"), systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                    .scrollPageWidth(isCompact ? 720 : .infinity)
                }
                .onChange(of: router.scrollSignal) { _, _ in
                    guard router.selection == .orders else { return }
                    withAnimation(.easeInOut(duration: 0.3)) {
                        proxy.scrollTo(TabRouter.topAnchor, anchor: .top)
                    }
                }
            }

        }
        .background(Theme.canvas)
        // The action bar is a safe-area inset, not an overlay pinned on top of the
        // list. SwiftUI then adds its measured height to the scroll view's own
        // inset, so the last card is always reachable: a hand-tuned bottom padding
        // is wrong the moment the text size, the bar or the home indicator changes.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryActionButton(title: L10n.t("Nauja rezervacija", "New booking", "Новая запись"), systemImage: "plus") {
                isCreating = true
            }
            .padding(.horizontal, isCompact ? 16 : 20)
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

    private var modeToggle: some View {
        Picker(L10n.t("Rodinys", "View", "Вид"), selection: $displayMode) {
            ForEach(DisplayMode.allCases) { mode in
                Text(mode.title).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("orders.mode")
        .tint(Theme.surfaceElevated)
    }

    private func open(_ job: Job) {
        if isWideLayout {
            withAnimation(.easeInOut(duration: 0.2)) {
                router.taskSelection = job.id
            }
        } else {
            router.push(.job(job.id))
        }
    }

    /// Keeps the tablet panel pointed at an order that still exists.
    private func syncWidePanelSelection() {
        guard isWideLayout else { return }
        if let current = router.taskSelection, store.job(id: current) != nil { return }
        router.taskSelection = visibleJobs.first?.id ?? store.todayJobs.first?.id
    }

    private var summaryHeader: some View {
        HStack(alignment: .center, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                // "Šiandien, gruodžio 11 d." didn't fit next to the stats on a
                // 375-pt iPhone and was cut to "Šiandien, gr…": the date gets its
                // own line, "Šiandien · weekday" the caption.
                Text(Formatters.longDate(Date()))
                    .font(.app(size: 17, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(L10n.t("Šiandien", "Today", "Сегодня") + " · " + Formatters.weekdayName(Date()))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(Theme.divider)
                .frame(width: 1, height: 34)
                .padding(.horizontal, 12)

            StatBlock(
                caption: L10n.t("Liko", "Left", "Осталось"),
                value: L10n.t("\(store.todayRemaining) iš \(store.todayJobs.count)", "\(store.todayRemaining) of \(store.todayJobs.count)", "\(store.todayRemaining) из \(store.todayJobs.count)")
            )

            if canSeeMoney {
                Rectangle()
                    .fill(Theme.divider)
                    .frame(width: 1, height: 34)
                    .padding(.horizontal, 12)

                StatBlock(caption: L10n.t("Priimta", "Received", "Принято"), value: Formatters.money(store.todayRevenue), tint: Theme.accent)
            }
        }
        .padding(.vertical, 4)
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(OrderFilter.allCases) { option in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            filter = option
                        }
                        UISelectionFeedbackGenerator().selectionChanged()
                    } label: {
                        Text(option.title)
                            .font(.app(size: 13, weight: .semibold))
                            .foregroundStyle(filter == option ? .white : Theme.textSecondary)
                            .padding(.horizontal, 16)
                            .frame(height: 36)
                            .background(
                                filter == option ? Theme.accent : Theme.surface,
                                in: Capsule()
                            )
                            .overlay {
                                if filter != option {
                                    Capsule().strokeBorder(Theme.divider, lineWidth: 1)
                                }
                            }
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
        .contentMargins(.horizontal, 0)
    }
}
