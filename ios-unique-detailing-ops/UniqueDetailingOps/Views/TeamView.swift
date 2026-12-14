import SwiftUI

/// Destinations pushed from the Team tab that are not a staff member.
nonisolated enum TeamRoute: Hashable, Sendable {
    case manageStaff
}

/// Team section: who is on shift, who has not shown up, hours for the day,
/// week and month. The master opens their own profile here; reception and the
/// manager see the whole team's attendance.
struct TeamView: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    @Environment(\.isWideLayout) private var isWideLayout

    @State private var isShowingNotifications: Bool = false

    var body: some View {
        @Bindable var router = router

        return NavigationStack(path: $router.teamPath) {
            Group {
                ScrollView {
                    VStack(spacing: 14) {
                        TopAnchor()

                        // On a tablet the team fills the width in two columns
                        // instead of a single narrow strip of cards.
                        LazyVGrid(
                            columns: isWideLayout
                                ? [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
                                : [GridItem(.flexible())],
                            spacing: 14
                        ) {
                            ForEach(store.activeStaff) { member in
                                NavigationLink(value: member.id) {
                                    StaffRow(member: member, isSelf: member.id == store.account?.id)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if store.can(.staffManage) {
                            manageStaffLink
                        }
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                    .readablePageWidth(isWideLayout ? 1100 : 720)
                }
                .senisClearance()
            }
            .background(Theme.canvas.ignoresSafeArea())
            // Section title with alerts and quick add on one line; no wordmark.
            .safeAreaInset(edge: .top, spacing: 0) {
                TabHeader(isShowingNotifications: $isShowingNotifications, onAdd: nil) {
                    let active = store.activeStaff
                    let onShift = active.filter { store.shiftState(for: $0).isOnShift }.count
                    let absent = active.filter { let state = store.shiftState(for: $0); return !state.isOnShift && !state.workedToday }.count
                    HStack(spacing: 8) {
                        HeaderChip(
                            systemImage: "circle.fill",
                            text: L10n.t("\(onShift) iš \(active.count) pamainoje", "\(onShift) of \(active.count) on shift", "\(onShift) из \(active.count) на смене"),
                            tint: onShift > 0 ? Theme.success : Theme.textTertiary
                        )
                        if absent > 0 {
                            HeaderChip(
                                systemImage: "exclamationmark.circle.fill",
                                text: L10n.t("Neatvyko: \(absent)", "Absent: \(absent)", "Не пришли: \(absent)"),
                                tint: Theme.warning
                            )
                        }
                    }
                }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
                    .background(Theme.canvas)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { staffID in
                StaffDetailView(staffID: staffID)
            }
            .navigationDestination(for: TeamRoute.self) { route in
                switch route {
                case .manageStaff:
                    StaffManagementView()
                }
            }
            .sheet(isPresented: $isShowingNotifications) {
                NotificationsSheet()
            }
        }
    }

    private var manageStaffLink: some View {
        NavigationLink(value: TeamRoute.manageStaff) {
            HStack(spacing: 12) {
                Image(systemName: "person.2.badge.gearshape")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(L10n.t("Pridėti, keisti rolę, uždaryti prieigą", "Add, change role, close access", "Добавить, сменить роль, закрыть доступ"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .brandCard(padding: 12)
        }
        .buttonStyle(.pressable)
    }

    private var todaySummary: some View {
        let members = store.activeStaff
        let onShift = members.filter { store.shiftState(for: $0).isOnShift }
        let absent = members.filter { member in
            let state = store.shiftState(for: member)
            return !state.isOnShift && !state.workedToday
        }

        return HStack(spacing: 0) {
            StatBlock(caption: L10n.t("Pamainoje", "On shift", "На смене"), value: L10n.t("\(onShift.count) iš \(members.count)", "\(onShift.count) of \(members.count)", "\(onShift.count) из \(members.count)"), tint: Theme.accent)
            Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                .padding(.horizontal, 12)
            StatBlock(caption: L10n.t("Neatvyko", "Absent", "Не пришли"), value: "\(absent.count)", tint: absent.isEmpty ? Theme.success : Theme.warning)
        }
        .brandCard(padding: 16)
    }
}

/// One team member row with live shift status.
struct StaffRow: View {
    @Environment(AppStore.self) private var store
    let member: StaffMember
    let isSelf: Bool

    var body: some View {
        let state = store.shiftState(for: member)

        return HStack(spacing: 12) {
            Text(member.initials)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 46, height: 46)
                .background(Theme.surfaceElevated, in: Circle())
                .overlay {
                    Circle().strokeBorder(isSelf ? Theme.accent : Theme.divider, lineWidth: isSelf ? 1.5 : 1)
                }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(member.fullName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    if isSelf {
                        Text(L10n.t("jūs", "you", "вы"))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.accent, in: Capsule())
                    }
                }
                Text(member.role.title)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 3) {
                if state.isOnShift {
                    TimelineView(.periodic(from: .now, by: 60)) { _ in
                        Text(Formatters.shiftLength(seconds: store.shiftState(for: member).secondsToday))
                    }
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.accent)
                    HStack(spacing: 4) {
                        Circle().fill(Theme.accent).frame(width: 6, height: 6)
                        Text(L10n.t("pamainoje", "on shift", "на смене"))
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.textTertiary)
                    }
                } else if state.workedToday {
                    Text(Formatters.duration(seconds: state.secondsToday))
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                    Text(L10n.t("pamaina uždaryta", "shift closed", "смена закрыта"))
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.textTertiary)
                } else {
                    Text(L10n.t("Neatvyko", "Absent", "Не пришёл"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.warning)
                }
            }
        }
        .brandCard()
    }
}

/// Detail of one team member: hours per period, attendance and — for the
/// signed-in person — the shift clock.
struct StaffDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.isWideLayout) private var isWideLayout

    let staffID: UUID

    @State private var isConfirmingSignOut: Bool = false

    private var member: StaffMember? {
        store.staffMember(id: staffID)
    }

    private var isSelf: Bool { member?.id == store.account?.id }

    var body: some View {
        Group {
            if let member {
                ScrollView {
                    VStack(spacing: 14) {
                        header(member)

                        if isSelf {
                            shiftCard
                        }

                        hoursCard(member)
                        outputCard(member)
                        currentJobsCard(member)

                        if isSelf {
                            accountCard(member)
                        }
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                    .readablePageWidth(720)
                }
            } else {
                EmptyStateView(
                    systemImage: "person.crop.circle.badge.questionmark",
                    title: L10n.t("Darbuotojas nerastas", "Staff member not found", "Сотрудник не найден"),
                    message: L10n.t("Galbūt jis studijoje nebedirba.", "They may no longer work at the studio.", "Возможно, он больше не работает в студии.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .confirmationDialog(L10n.t("Atsijungti nuo paskyros?", "Sign out of the account?", "Выйти из аккаунта?"), isPresented: $isConfirmingSignOut, titleVisibility: .visible) {
            Button(L10n.t("Atsijungti", "Sign out", "Выйти"), role: .destructive) { store.signOut() }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) {}
        }
    }

    private func header(_ member: StaffMember) -> some View {
        HStack(spacing: 14) {
            Text(member.initials)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 60, height: 60)
                .background(Theme.surfaceElevated, in: Circle())
                .overlay {
                    Circle().strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1.5)
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(member.fullName)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(member.role.subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                AccentRule(width: 30)
            }
            Spacer()
        }
        .padding(.vertical, 6)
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

    private func hoursCard(_ member: StaffMember) -> some View {
        HStack(spacing: 0) {
            hourStat(L10n.t("Šiandien", "Today", "Сегодня"), store.shiftSeconds(for: member.id, period: .day))
            Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                .padding(.horizontal, 12)
            hourStat(L10n.t("Savaitė", "Week", "Неделя"), store.shiftSeconds(for: member.id, period: .week))
            Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                .padding(.horizontal, 12)
            hourStat(L10n.t("Mėnuo", "Month", "Месяц"), store.shiftSeconds(for: member.id, period: .month))
        }
        .brandCard(padding: 16)
    }

    private func hourStat(_ caption: String, _ seconds: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(caption)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
            Text(Formatters.duration(seconds: seconds))
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func outputCard(_ member: StaffMember) -> some View {
        let completed = store.jobs.filter { $0.assignedTo == member.fullName && $0.status == .done }
        let weekStart = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let thisWeek = completed.filter { ($0.completedAt ?? $0.end) >= weekStart }.count

        return HStack(spacing: 0) {
            StatBlock(caption: L10n.t("Atlikta per savaitę", "Completed this week", "Выполнено за неделю"), value: "\(thisWeek)", tint: Theme.accent)
            Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                .padding(.horizontal, 12)
            StatBlock(caption: L10n.t("Iš viso užsakymų", "Total orders", "Всего заказов"), value: "\(completed.count)")
        }
        .brandCard(padding: 16)
    }

    private func currentJobsCard(_ member: StaffMember) -> some View {
        let active = store.jobs
            .filter { $0.assignedTo == member.fullName && $0.status.isInStudio }
            .sorted { $0.start < $1.start }

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Automobiliai darbe", "Cars in progress", "Машины в работе"), trailing: "\(active.count)")

            if active.isEmpty {
                Text(L10n.t("Aktyvių užsakymų nėra.", "No active orders.", "Активных заказов нет."))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                ForEach(active) { job in
                    HStack(spacing: 12) {
                        VehicleThumbnail(assetName: job.assetName, width: 44, height: 44, cornerRadius: 10)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(job.vehicle) · \(job.customerName)")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Text("\(job.service) · \(job.timeRangeText)")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        StatusBadge(status: job.status, compact: true)
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .brandCard()
    }

    private func accountCard(_ member: StaffMember) -> some View {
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
                Text(member.email)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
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
