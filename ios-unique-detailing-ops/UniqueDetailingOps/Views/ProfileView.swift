import SwiftUI

/// Account screen, pushed from the Studio tab: the signed-in person's shift,
/// performance and sign-out. Masters see no money data here.
struct ProfileView: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    @Environment(\.isWideLayout) private var isWideLayout

    @State private var isShowingNotifications: Bool = false
    @State private var isConfirmingSignOut: Bool = false

    private var account: StaffMember? { store.account }
    private var canSeeMoney: Bool { store.role.canSeeMoney }

    private var targetProgress: Double {
        guard let account, account.dailyTarget > 0 else { return 0 }
        return Double(store.completedToday.count) / Double(account.dailyTarget)
    }

    var body: some View {
        Group {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        TopAnchor()
                        profileHeader

                        if isWideLayout {
                            // Tablet: cards pair up instead of forming one thin strip.
                            HStack(alignment: .top, spacing: 14) {
                                VStack(spacing: 14) {
                                    shiftCard
                                    weeklyChart
                                    accountCard
                                }
                                .frame(maxWidth: .infinity)

                                VStack(spacing: 14) {
                                    statsCard
                                    recentJobsCard
                                }
                                .frame(maxWidth: .infinity)
                            }
                        } else {
                            shiftCard
                            statsCard
                            weeklyChart
                            recentJobsCard
                            accountCard
                        }
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                    .readablePageWidth(isWideLayout ? 1000 : 720)
                }
                .onChange(of: router.scrollSignal) { _, _ in
                    guard router.selection == .studio else { return }
                    withAnimation(.easeInOut(duration: 0.3)) {
                        proxy.scrollTo(TabRouter.topAnchor, anchor: .top)
                    }
                }
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
        .toolbar { BrandToolbar(isShowingNotifications: $isShowingNotifications) }
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isShowingNotifications) {
            NotificationsSheet()
        }
        .confirmationDialog(L10n.t("Atsijungti nuo paskyros?", "Sign out of the account?", "Выйти из аккаунта?"), isPresented: $isConfirmingSignOut, titleVisibility: .visible) {
            Button(L10n.t("Atsijungti", "Sign out", "Выйти"), role: .destructive) { store.signOut() }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) {}
        }
    }

    // MARK: - Header

    private var profileHeader: some View {
        HStack(spacing: 14) {
            Text(account?.initials ?? "—")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 60, height: 60)
                .background(Theme.surfaceElevated, in: Circle())
                .overlay {
                    Circle().strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1.5)
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(account?.fullName ?? L10n.t("Meistras", "Technician", "Мастер"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(account?.role.title ?? L10n.t("Studijos darbuotojas", "Studio staff member", "Сотрудник студии"))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                AccentRule(width: 30)
            }
            Spacer()
        }
        .padding(.vertical, 6)
    }

    // MARK: - Shift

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

    // MARK: - Stats

    private var statsCard: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                metric(
                    caption: L10n.t("Atlikta užsakymų", "Orders completed", "Заказов выполнено"),
                    value: "\(store.completedToday.count)",
                    detail: L10n.t("šiandien", "today", "сегодня")
                )
                metric(
                    caption: L10n.t("Vidutinis laikas", "Average time", "Среднее время"),
                    value: Formatters.duration(seconds: store.averageJobSeconds),
                    detail: L10n.t("užsakymui", "per order", "на заказ")
                )
                if canSeeMoney {
                    metric(
                        caption: L10n.t("Užsakymų pajamos", "Order revenue", "Выручка заказов"),
                        value: Formatters.money(store.earnedThisWeek),
                        detail: L10n.t("per savaitę", "this week", "за неделю"),
                        tint: Theme.accent
                    )
                } else {
                    metric(
                        caption: L10n.t("Per savaitę", "This week", "За неделю"),
                        value: "\(weekCompletedCount)",
                        detail: L10n.t("užsakymų", "orders", "заказов")
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            RingGauge(
                progress: targetProgress,
                caption: L10n.t("nuo normos", "of target", "от нормы"),
                value: "\(Int(min(targetProgress, 1) * 100))%"
            )
        }
        .brandCard(padding: 16)
    }

    private var weekCompletedCount: Int {
        let weekStart = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return store.jobs.filter {
            $0.status == .done && ($0.completedAt ?? $0.end) >= weekStart
        }.count
    }

    private func metric(caption: String, value: String, detail: String, tint: Color = Theme.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(caption)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    // MARK: - Weekly chart

    private var weeklyChart: some View {
        let data = store.weeklyCompletion()
        let maxCount = max(data.map(\.count).max() ?? 1, 1)

        return VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: L10n.t("Savaitė", "Week", "Неделя"), trailing: L10n.t("Užsakymų: \(data.reduce(0) { $0 + $1.count })", "\(data.reduce(0) { $0 + $1.count }) orders", "\(data.reduce(0) { $0 + $1.count }) заказов"))

            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(data.enumerated()), id: \.offset) { _, entry in
                    VStack(spacing: 7) {
                        Text(entry.count > 0 ? "\(entry.count)" : "")
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.textSecondary)
                        RoundedRectangle(cornerRadius: 5)
                            .fill(entry.count > 0 ? Theme.accent : Theme.surfaceElevated)
                            .frame(height: max(CGFloat(entry.count) / CGFloat(maxCount) * 88, 6))
                            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: entry.count)
                        Text(entry.label)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 130, alignment: .bottom)
        }
        .brandCard(padding: 16)
    }

    // MARK: - Recent jobs

    private var recentJobsCard: some View {
        let recent = store.jobs
            .filter { $0.status == .done }
            .sorted { ($0.completedAt ?? $0.end) > ($1.completedAt ?? $1.end) }
            .prefix(5)

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Paskutiniai atiduoti", "Recently handed over", "Последние выданные"))

            if recent.isEmpty {
                Text(L10n.t("Atiduotų užsakymų dar nėra.", "No orders handed over yet.", "Выданных заказов пока нет."))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(recent.enumerated()), id: \.element.id) { index, job in
                        HStack(spacing: 12) {
                            VehicleThumbnail(assetName: job.assetName, width: 40, height: 40, cornerRadius: 9)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(job.vehicle)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(job.service)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.textTertiary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                if canSeeMoney {
                                    Text(Formatters.money(job.total))
                                        .font(.system(size: 13, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(Theme.textPrimary)
                                }
                                Text(Formatters.time(job.completedAt ?? job.end))
                                    .font(.system(size: 11))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }
                        .padding(.vertical, 9)
                        if index < recent.count - 1 {
                            Divider().background(Theme.divider)
                        }
                    }
                }
            }
        }
        .brandCard()
    }

    // MARK: - Account

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Paskyra", "Account", "Аккаунт"))

            HStack(spacing: 12) {
                Image(systemName: "envelope")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textTertiary)
                    .frame(width: 22)
                Text("E-mail")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text(account?.email ?? "—")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
            }
            .padding(.vertical, 4)

            Divider().background(Theme.divider)

            HStack(spacing: 12) {
                Image(systemName: "target")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textTertiary)
                    .frame(width: 22)
                Text(L10n.t("Pamainos užduočių norma", "Daily task target", "Норма задач в смену"))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("\(account?.dailyTarget ?? 0)")
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
            }
            .padding(.vertical, 4)

            Divider().background(Theme.divider)

            Button {
                isConfirmingSignOut = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 13))
                        .frame(width: 22)
                    Text(L10n.t("Atsijungti nuo paskyros", "Sign out of the account", "Выйти из аккаунта"))
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                }
                .foregroundStyle(Theme.accent)
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
        }
        .brandCard()
    }
}
