import SwiftUI

/// The studio's control centre, built in the iPhone Settings idiom.
///
/// Settings is the interface every iPhone owner already knows: a large title, a
/// search field, an account row on top, then inset-grouped sections of rows with
/// coloured icon tiles. Borrowing that layout means nobody has to learn this
/// screen — and it keeps Apple's own spacing, row heights and swipe-back
/// behaviour instead of a hand-rolled imitation.
///
/// What it shows is still ours and still honest: status, attention, then things
/// that can be changed. The catalogue, the search, the pinned rows and the
/// account row all read one source (`StudioCatalog`), filtered once by
/// permission, so a section can never appear in one place and be missing from
/// another.
struct StudioView: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    @Environment(\.isWideLayout) private var isWideLayout

    @State private var isShowingNotifications: Bool = false
    @State private var query: String = ""
    @State private var isShowingWhatsNew = false

    var body: some View {
        @Bindable var router = router

        return NavigationStack(path: $router.studioPath) {
            List {
                if isSearching {
                    searchResults
                } else {
                    accountSection
                    whatsNewSection
                    statusSection
                    attentionSection
                    pinnedSection
                    catalogueSections
                    snapshotSection
                    recentChangesSection
                }
            }
            .senisClearance()
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            // A settings row becomes unreadable when its title and its value sit at
            // opposite ends of a tablet, so the list keeps a phone-like measure and
            // is centred instead of stretched edge to edge.
            .readablePageWidth(isWideLayout ? 820 : .infinity)
            .background(Theme.canvas)
            .scrollDismissesKeyboard(.immediately)
            // Search sits in the header row beside Senis and the bell (no empty
            // band above it), the same header as the other tabs.
            .safeAreaInset(edge: .top, spacing: 0) {
                TabHeader(isShowingNotifications: $isShowingNotifications, onAdd: nil) {
                    searchField
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 8)
                .frame(maxWidth: isWideLayout ? 820 : .infinity)
                .frame(maxWidth: .infinity)
                .background(Theme.canvas)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: NavRoute.self) { route in
                destination(route)
            }
            .navigationDestination(for: StudioDestination.self) { destination in
                StudioDestinationView(destination: destination)
            }
            .sheet(isPresented: $isShowingNotifications) {
                NotificationsSheet()
            }
            .sheet(isPresented: $isShowingWhatsNew) {
                WhatsNewSheet()
            }
            .onChange(of: router.selection) { _, tab in
                if tab != .studio { isSearchFocused = false }
            }
            .onChange(of: router.studioPath.count) { _, _ in
                // Opening a result or a section also closes the keyboard.
                isSearchFocused = false
            }
        }
    }

    @FocusState private var isSearchFocused: Bool

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.app(size: 15, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
            TextField(L10n.t("Paieška studijoje", "Search the studio", "Поиск по студии"), text: $query)
                .font(.app(size: 16))
                .foregroundStyle(Theme.textPrimary)
                .focused($isSearchFocused)
                .submitLabel(.search)
                .onSubmit { isSearchFocused = false }
                .autocorrectionDisabled()
                .accessibilityIdentifier("studio.search")
            if !query.isEmpty {
                Button {
                    query = ""
                    isSearchFocused = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.app(size: 16))
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.t("Išvalyti paiešką", "Clear search", "Очистить поиск"))
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.divider, lineWidth: 1))
    }

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var notificationsButton: some View {
        Button {
            isShowingNotifications = true
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "bell")
                    .font(.app(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 34, height: 34)
                    .toolbarDisc()
                if store.unreadNotificationCount > 0 {
                    Text("\(min(store.unreadNotificationCount, 9))")
                        .font(.app(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 17, height: 17)
                        .background(Theme.accent, in: Circle())
                        .offset(x: 3, y: -3)
                }
            }
            // Disc stays 34pt; the tap area meets Apple's 44pt minimum.
            .frame(width: 44, height: 44)
            .contentShape(.rect)
        }
        .accessibilityLabel(L10n.t("Pranešimai", "Notifications", "Уведомления"))
    }

    // MARK: - Account

    /// The equivalent of the Apple ID row: who is signed in, in what role.
    private var accountSection: some View {
        Section {
            NavigationLink(value: StudioDestination.account) {
                HStack(spacing: 14) {
                    Text(store.account?.initials ?? "—")
                        .font(.app(size: 21, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 58, height: 58)
                        .background(Theme.surfaceElevated, in: Circle())

                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.account?.fullName ?? L10n.t("Neprisijungta", "Not signed in", "Не выполнен вход"))
                            .font(.app(size: 18, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        if let email = store.account?.email, !email.isEmpty {
                            Text(email)
                                .font(.app(size: 13))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                        HStack(spacing: 6) {
                            RolePill(text: store.role.title, tint: Theme.accent)
                            #if DEBUG
                            if store.environment != .production {
                                RolePill(text: store.environment.title, tint: Theme.warning)
                            }
                            #endif
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(Theme.surface)
        }
    }

    // MARK: - What's new

    /// The update list again, whenever someone wants to look.
    private var whatsNewSection: some View {
        Section {
            Button {
                isShowingWhatsNew = true
            } label: {
                HStack(spacing: 12) {
                    SettingsIcon(symbol: "sparkles", tint: Theme.accent)
                    Text(L10n.t("Kas naujo", "What's new", "Что нового"))
                        .font(.app(size: 16))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(WhatsNewSheet.version)
                        .font(.app(size: 14))
                        .foregroundStyle(Theme.textSecondary)
                    Image(systemName: "chevron.right")
                        .font(.app(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                        .accessibilityHidden(true)
                }
            }
            .listRowBackground(Theme.surface)
        }
    }

    // MARK: - System status

    private var statusSection: some View {
        Section {
            NavigationLink(value: StudioDestination.systemHealth) {
                HStack(spacing: 12) {
                    SettingsIcon(symbol: "waveform.path.ecg", tint: statusTint)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(L10n.t("Sistemos būklė", "System status", "Состояние системы"))
                            .font(.app(size: 16))
                            .foregroundStyle(Theme.textPrimary)
                        Text(store.systemHeadline)
                            .font(.app(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 6)

                    // One mark per component: the honest strip, kept small.
                    HStack(spacing: 3) {
                        ForEach(store.systemComponents) { component in
                            Circle()
                                .fill(tint(for: component.state))
                                .frame(width: 5, height: 5)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .listRowBackground(Theme.surface)
        }
    }

    private var statusTint: Color {
        let components = store.systemComponents
        if components.contains(where: { $0.state == .unavailable }) { return Theme.accent }
        if components.contains(where: { $0.state == .degraded || $0.state == .notConfigured }) {
            return Theme.warning
        }
        return Theme.success
    }

    private func tint(for state: ComponentState) -> Color {
        switch state {
        case .operational: return Theme.success
        case .degraded: return Theme.warning
        case .unavailable: return Theme.accent
        case .notConfigured: return Theme.divider
        }
    }

    // MARK: - Attention

    /// Only rendered when the studio genuinely has something wrong. An absent
    /// section is the correct way to say "nothing needs you".
    @ViewBuilder
    private var attentionSection: some View {
        let alerts = store.studioAlerts
        if !alerts.isEmpty {
            Section {
                ForEach(alerts.prefix(5)) { alert in
                    alertRow(alert)
                        .listRowBackground(Theme.surface)
                }
            } header: {
                sectionHeader(L10n.t("Reikia dėmesio", "Attention required", "Требует внимания"))
            }
        }
    }

    @ViewBuilder
    private func alertRow(_ alert: StudioAlert) -> some View {
        let content = HStack(spacing: 12) {
            SettingsIcon(symbol: alert.symbol, tint: tint(for: alert.severity))

            VStack(alignment: .leading, spacing: 3) {
                Text(alert.title)
                    .font(.app(size: 16))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(alert.detail)
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)

        if let destination = alert.destination {
            NavigationLink(value: destination) { content }
        } else {
            content
        }
    }

    private func tint(for severity: AlertSeverity) -> Color {
        switch severity {
        case .critical, .high: return Theme.accent
        case .medium: return Theme.warning
        case .low, .info: return Theme.textSecondary
        }
    }

    // MARK: - Pinned

    @ViewBuilder
    private var pinnedSection: some View {
        let pinned = store.pinnedStudioSections
        if !pinned.isEmpty {
            Section {
                ForEach(pinned) { section in
                    StudioSettingsRow(section: section)
                        .listRowBackground(Theme.surface)
                }
            } header: {
                sectionHeader(L10n.t("Prisegta", "Pinned", "Закреплено"))
            } footer: {
                sectionFooter(L10n.t(
                    "Palaikykite bet kurią skiltį, kad ją prisegtumėte ar atsegtumėte.", "Hold any section to pin or unpin it.", "Удерживайте любой раздел, чтобы закрепить или открепить его."
                ))
            }
        }
    }

    // MARK: - Catalogue

    private var catalogueSections: some View {
        ForEach(store.availableStudioGroups, id: \.self) { group in
            Section {
                ForEach(store.studioSections(in: group)) { section in
                    StudioSettingsRow(section: section)
                        .listRowBackground(Theme.surface)
                }
            } header: {
                sectionHeader(group.title)
            }
        }
    }

    // MARK: - Snapshot

    /// Laid out like the rows of Settings → About: label on the left, the real
    /// number on the right. «—» when the studio holds nothing yet.
    private var snapshotSection: some View {
        Section {
            ForEach(store.businessSnapshot) { metric in
                HStack {
                    Text(metric.caption)
                        .font(.app(size: 16))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer(minLength: 8)
                    Text(metric.value)
                        .font(.app(size: 16))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                }
                .listRowBackground(Theme.surface)
            }
        } header: {
            sectionHeader(L10n.t("Studija skaičiais", "Studio in numbers", "Студия в цифрах"))
        }
    }

    // MARK: - Recent changes

    @ViewBuilder
    private var recentChangesSection: some View {
        if store.can(.auditRead) {
            let changes = store.recentStudioChanges
            Section {
                if changes.isEmpty {
                    Text(L10n.t("Nustatymų pakeitimų dar nebuvo.", "No configuration changes yet.", "Изменений настроек пока не было."))
                        .font(.app(size: 14))
                        .foregroundStyle(Theme.textSecondary)
                        .listRowBackground(Theme.surface)
                } else {
                    ForEach(changes) { event in
                        HStack(spacing: 12) {
                            SettingsIcon(symbol: event.action.symbol, tint: Theme.textSecondary)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(event.action.title)
                                    .font(.app(size: 15))
                                    .foregroundStyle(Theme.textPrimary)
                                Text("\(event.actorName) · \(Formatters.historyDate(event.date))")
                                    .font(.app(size: 12))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 2)
                        .listRowBackground(Theme.surface)
                    }

                    NavigationLink(value: StudioDestination.audit) {
                        Text(L10n.t("Atidaryti veiksmų žurnalą", "Open the audit journal", "Открыть журнал действий"))
                            .font(.app(size: 16))
                            .foregroundStyle(Theme.accent)
                    }
                    .listRowBackground(Theme.surface)
                }
            } header: {
                sectionHeader(L10n.t("Paskutiniai pakeitimai", "Recent changes", "Последние изменения"))
            }
        }
    }

    // MARK: - Search

    @ViewBuilder
    private var searchResults: some View {
        let results = store.searchStudio(query)

        if results.isEmpty {
            Section {
                EmptyStateView(
                    systemImage: "magnifyingglass",
                    title: L10n.t("Nieko nerasta", "Nothing found", "Ничего не найдено"),
                    message: L10n.t(
                        "Pabandykite „kaina“, „žurnalas“, „darbuotojas“ arba „duomenys“.", "Try “price”, “journal”, “staff” or “data”.", "Попробуйте «цена», «журнал», «сотрудник» или «данные»."
                    )
                )
                .listRowBackground(Color.clear)
            }
        } else {
            ForEach(StudioGroup.allCases, id: \.self) { group in
                let sections = results.filter { $0.group == group }
                if !sections.isEmpty {
                    Section {
                        ForEach(sections) { section in
                            StudioSettingsRow(section: section)
                                .listRowBackground(Theme.surface)
                        }
                    } header: {
                        sectionHeader(group.title)
                    }
                }
            }
        }
    }

    // MARK: - Shared bits

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.app(size: 12, weight: .semibold))
            .foregroundStyle(Theme.textTertiary)
            .tracking(0.4)
    }

    private func sectionFooter(_ text: String) -> some View {
        Text(text)
            .font(.app(size: 12))
            .foregroundStyle(Theme.textTertiary)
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
}

// MARK: - Row

/// One catalogue entry in the Settings idiom: coloured icon tile, title, and a
/// system chevron. Long-press pins it to the top.
struct StudioSettingsRow: View {
    @Environment(AppStore.self) private var store
    let section: StudioSection

    var body: some View {
        NavigationLink(value: section.destination) {
            HStack(spacing: 12) {
                SettingsIcon(symbol: section.symbol, tint: section.tint)

                VStack(alignment: .leading, spacing: 2) {
                    Text(section.title)
                        .font(.app(size: 16))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Text(section.subtitle)
                        .font(.app(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if store.isStudioPinned(section.id) {
                    Image(systemName: "pin.fill")
                        .font(.app(size: 10))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.vertical, 2)
        }
        .contextMenu {
            Button {
                store.toggleStudioPin(section.id)
                UISelectionFeedbackGenerator().selectionChanged()
            } label: {
                Label(
                    store.isStudioPinned(section.id)
                        ? L10n.t("Atsegti", "Unpin", "Открепить")
                        : L10n.t("Prisegti viršuje", "Pin to top", "Закрепить наверху"),
                    systemImage: store.isStudioPinned(section.id) ? "pin.slash" : "pin"
                )
            }
        }
        .accessibilityLabel("\(section.title). \(section.subtitle)")
    }
}

/// The rounded, tinted glyph tile that makes a list read as iOS Settings.
struct SettingsIcon: View {
    let symbol: String
    let tint: Color

    /// "UM…" names are the studio's own UM Line icons (same as web and Android);
    /// anything else is an SF Symbol.
    @ViewBuilder
    private var icon: some View {
        if symbol.hasPrefix("UM") {
            Image(symbol)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
        } else {
            Image(systemName: symbol)
                .font(.app(size: 14, weight: .semibold))
        }
    }

    var body: some View {
        icon
            .foregroundStyle(.white)
            .frame(width: 29, height: 29)
            .background(tint, in: .rect(cornerRadius: 7))
            .accessibilityHidden(true)
    }
}

extension StudioSection {
    /// Tile colour. Settings uses colour to make rows findable by memory rather
    /// than by reading, so each section keeps a stable, distinct tint drawn from
    /// the studio palette.
    var tint: Color {
        switch id {
        case "inventory": return Theme.warning
        case "priceList": return Theme.accent
        case "appearance": return Theme.info
        case "team": return Theme.info
        case "permissions": return Theme.success
        case "account": return Theme.accent
        case "reports": return Theme.success
        case "finance": return Theme.success
        case "compliance": return Theme.info
        case "dataRequests": return Theme.warning
        case "security": return Theme.accent
        case "sessions": return Theme.info
        case "notifications": return Theme.accent
        case "audit": return Theme.textSecondary
        case "integrations": return Theme.info
        case "systemHealth": return Theme.success
        case "support": return Theme.textSecondary
        case "sync": return Theme.info
        default: return Theme.textSecondary
        }
    }
}

/// Compact role / environment badge used in the account row.
struct RolePill: View {
    let text: String
    var tint: Color

    var body: some View {
        Text(text)
            .font(.app(size: 11, weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(tint.opacity(0.14), in: Capsule())
    }
}

#Preview {
    StudioView()
        .environment(AppStore.ephemeral())
        .environment(TabRouter())
}
