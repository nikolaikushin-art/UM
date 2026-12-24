import SwiftUI

/// Typed navigation destinations: an order card or a client card.
nonisolated enum NavRoute: Hashable {
    case job(UUID)
    case client(UUID)
}

/// The root sections of the app. Each role gets its own subset:
/// masters never see the clients section, everyone else sees all five.
enum AppTab: String, CaseIterable, Identifiable {
    case today
    case orders
    case clients
    case team
    case studio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return L10n.t("Šiandien", "Today", "Сегодня")
        case .orders: return L10n.t("Užsakymai", "Orders", "Заказы")
        case .clients: return L10n.t("Klientai", "Clients", "Клиенты")
        case .team: return L10n.t("Komanda", "Team", "Команда")
        case .studio: return L10n.t("Studija", "Studio", "Студия")
        }
    }

    /// Outline glyph for the unselected state.
    ///
    /// Apple's own bars carry an outline when idle and the same glyph filled when
    /// selected, so the active section reads instantly without relying on the
    /// accent colour alone — which matters for a red/grey palette under a
    /// colour-vision deficiency.
    var symbol: String {
        switch self {
        case .today: return "sun.max"
        case .orders: return "list.bullet.rectangle"
        // A client is a record we hold (card with a person), the team is a group
        // of people. person.2 and person.3 were two near-identical silhouettes
        // side by side in the bar — unreadable at 17pt and indistinguishable at a
        // glance, which is the only size that matters here.
        case .clients: return "person.text.rectangle"
        case .team: return "person.3"
        case .studio: return "building.2"
        }
    }

    /// The studio's own UM Line icon (same drawing as on the web and Android).
    var icon: String {
        switch self {
        case .today: return "UMToday"
        case .orders: return "UMOrders"
        case .clients: return "UMClients"
        case .team: return "UMTeam"
        case .studio: return "UMStudio"
        }
    }

    /// Filled counterpart shown while the section is open.
    var selectedSymbol: String {
        switch self {
        case .today: return "sun.max.fill"
        case .orders: return "list.bullet.rectangle.fill"
        case .clients: return "person.text.rectangle.fill"
        case .team: return "person.3.fill"
        case .studio: return "building.2.fill"
        }
    }

    static func tabs(for role: StaffRole) -> [AppTab] {
        switch role {
        case .master: return [.today, .orders, .team, .studio]
        case .reception, .manager: return AppTab.allCases
        }
    }
}

/// Owns the selected section and the per-section navigation state that must
/// survive switching tabs, and broadcasts "scroll back to top" when the
/// already-active section is tapped again.
@Observable
final class TabRouter {
    var selection: AppTab = .today {
        // Every tab stays alive (only hidden), so a search field focused on one
        // tab kept the keyboard up on the next — with no visible field to close
        // it. Leaving a tab always puts the keyboard away.
        didSet {
            if oldValue != selection { Self.dismissKeyboard() }
        }
    }
    private(set) var scrollSignal: Int = 0

    static func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    // Heterogeneous on purpose. A typed `[NavRoute]` path can only ever carry
    // NavRoute values: a link offering any other type (a Studio section, a staff
    // id) is silently ignored and the row simply does nothing when tapped.
    // `NavigationPath` accepts every Hashable value the stack declares a
    // destination for.
    /// The zone shown in detail on Šiandien (nil = all zones at a glance).
    var zoneFocus: String?
    /// Senis: opened from the header capsule on every tab.
    var isAssistantOpen = false
    /// Things that need attention now, shown as a badge on Senis' button.
    var assistantAttention = 0

    var todayPath = NavigationPath()
    var ordersPath = NavigationPath()
    var clientsPath = NavigationPath()
    var teamPath = NavigationPath()
    var studioPath = NavigationPath()

    /// Set by the "New order" quick action; Today opens the booking sheet and clears it.
    var wantsNewOrder = false

    /// Order shown in the right-hand panel on wide layouts.
    var taskSelection: UUID?
    /// Stock position shown in the right-hand panel on wide layouts.
    var inventorySelection: UUID?

    /// Identifier of the invisible anchor placed at the top of each section.
    static let topAnchor: String = "tab.top.anchor"

    /// True while a full-screen detail is pushed, so the bottom bar can step aside.
    var isDetailPresented: Bool {
        switch selection {
        case .today: return !todayPath.isEmpty
        case .orders: return !ordersPath.isEmpty
        case .clients: return !clientsPath.isEmpty
        case .team: return !teamPath.isEmpty
        case .studio: return !studioPath.isEmpty
        }
    }

    func push(_ route: NavRoute) {
        switch selection {
        case .today: todayPath.append(route)
        case .orders: ordersPath.append(route)
        case .clients: clientsPath.append(route)
        case .team: teamPath.append(route)
        case .studio: studioPath.append(route)
        }
    }

    /// Tapping the current tab works like iOS: first back to the section's
    /// root screen, then (tapped again) to the top of it.
    func select(_ tab: AppTab) {
        guard selection == tab else {
            selection = tab
            return
        }
        switch tab {
        case .today where !todayPath.isEmpty: todayPath = NavigationPath()
        case .orders where !ordersPath.isEmpty: ordersPath = NavigationPath()
        case .clients where !clientsPath.isEmpty: clientsPath = NavigationPath()
        case .team where !teamPath.isEmpty: teamPath = NavigationPath()
        case .studio where !studioPath.isEmpty: studioPath = NavigationPath()
        default: scrollSignal &+= 1
        }
    }

    /// Jumps to another section and immediately opens a card there —
    /// used by search results and cross-links.
    func open(_ route: NavRoute, in tab: AppTab) {
        selection = tab
        push(route)
    }

    func reset() {
        selection = .today
        todayPath = NavigationPath()
        ordersPath = NavigationPath()
        clientsPath = NavigationPath()
        teamPath = NavigationPath()
        studioPath = NavigationPath()
        taskSelection = nil
        inventorySelection = nil
    }
}

/// Custom bottom navigation. Replaces the system tab bar so placement and
/// styling stay identical on iPhone and iPad — iPadOS otherwise relocates the
/// standard control into a floating strip at the top of the screen.
struct BottomTabBar: View {
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let tabs: [AppTab]
    let selection: AppTab
    /// Tablets get a wider bar and slightly larger targets for wall-mounted use.
    var isWide: Bool = false
    let onSelect: (AppTab) -> Void

    @Namespace private var highlight

    /// A landscape phone has very little height to spend, but a navigation
    /// target may never drop below Apple's 44pt minimum — so the bar tightens
    /// to exactly that floor and no further.
    private var itemHeight: CGFloat {
        if isWide { return 54 }
        return verticalSizeClass == .compact ? 44 : 48
    }

    var body: some View {
        HStack(spacing: isWide ? 8 : 4) {
            ForEach(tabs) { tab in
                Button {
                    onSelect(tab)
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    item(tab)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(tab.title)
                .accessibilityIdentifier("tab.\(tab.rawValue)")
                .accessibilityAddTraits(selection == tab ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(.horizontal, isWide ? 16 : 10)
        .frame(maxWidth: isWide ? 760 : 540)
        .frame(maxWidth: .infinity)
        .padding(.top, verticalSizeClass == .compact ? 5 : 8)
        .padding(.bottom, 4)
        // The bar is chrome, not content: past this size the labels would push
        // the bar into a third of the screen instead of scaling with the text.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .background {
            // Extends under the home indicator so no canvas strip shows below the bar.
            Theme.surface.ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Theme.divider)
                .frame(height: 1)
        }
    }

    private func item(_ tab: AppTab) -> some View {
        let isActive = selection == tab

        return VStack(spacing: 4) {
            Image(tab.icon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: isWide ? 24 : 22, height: isWide ? 24 : 22)
                .scaleEffect(isActive ? 1.06 : 1)
            Text(tab.title)
                .font(.app(size: isWide ? 12 : 11, weight: isActive ? .semibold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(isActive ? Theme.accent : Theme.textSecondary)
        .frame(maxWidth: .infinity)
        // Minimum, not fixed: a fixed height crops the label outright once the
        // person raises the system text size.
        .frame(minHeight: itemHeight)
        .background {
            if isActive {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Theme.surfaceElevated)
                    .matchedGeometryEffect(id: "tabHighlight", in: highlight)
            }
        }
        .contentShape(.rect)
        .animation(.easeInOut(duration: 0.2), value: isActive)
    }
}

/// Invisible marker used by `scrollTo` when a section is re-selected.
struct TopAnchor: View {
    var body: some View {
        Color.clear
            .frame(height: 0)
            .id(TabRouter.topAnchor)
    }
}

extension View {
    /// Keeps every section alive so scroll position and open cards survive switching.
    func tabVisible(_ isVisible: Bool) -> some View {
        opacity(isVisible ? 1 : 0)
            .allowsHitTesting(isVisible)
            .accessibilityHidden(!isVisible)
            .zIndex(isVisible ? 1 : 0)
    }
}

extension View {
    /// Room at the end of a tab's scrolling content for Senis' floating
    /// button, so the last row can always be scrolled clear of it.
    func senisClearance() -> some View {
        // Senis now lives in the header; a little air at the end is enough.
        safeAreaPadding(.bottom, 12)
    }
}


/// Big zone switches above the tab bar on Šiandien: one per active zone, so a
/// zone tablet or a phone jumps straight into that zone's dashboard. Tapping
/// the selected zone again returns to all zones. New zones appear by themselves.
struct ZoneSwitcherBar: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    var isWide: Bool = false
    @Namespace private var highlight

    var body: some View {
        let board = Zones.workshopBoard(zones: store.zones, bays: store.bays, jobs: store.jobs).filter { !$0.bays.isEmpty }
        if !board.isEmpty {
            Group {
                if board.count <= 3 {
                    // Like the Apžvalga | Pajamos switch: one quiet track, full width.
                    HStack(spacing: 3) { switches(board, minWidth: 0) }
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 3) { switches(board, minWidth: 112) }
                    }
                }
            }
            .padding(3)
            .background(Theme.surfaceElevated.opacity(0.7), in: .rect(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.divider, lineWidth: 1))
            .padding(.horizontal, isWide ? 16 : 12)
            .frame(maxWidth: isWide ? 760 : .infinity)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Theme.surface)
            .overlay(alignment: .top) { Rectangle().fill(Theme.divider).frame(height: 1) }
            .animation(.easeInOut(duration: 0.2), value: router.zoneFocus)
        }
    }

    @ViewBuilder
    private func switches(_ board: [BoardZone], minWidth: CGFloat) -> some View {
        ForEach(board) { row in
            let isOn = router.zoneFocus == row.zone.id
            Button {
                router.zoneFocus = isOn ? nil : row.zone.id
                UISelectionFeedbackGenerator().selectionChanged()
            } label: {
                VStack(spacing: 1) {
                    Text(Zones.zoneTitle(row.zone.name))
                        .font(.app(size: isWide ? 15 : 14, weight: isOn ? .semibold : .medium))
                        .foregroundStyle(isOn ? Theme.textPrimary : Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text("\(row.occupied)/\(row.bays.count)")
                        .font(.app(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(isOn ? Theme.accent : Theme.textTertiary)
                }
                .frame(minWidth: minWidth)
                .frame(maxWidth: .infinity, minHeight: isWide ? 48 : 44)
                .padding(.horizontal, 4)
                .background {
                    if isOn {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            // Same lift as the system segmented control: grey on dark, white on light.
                            .fill(Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.36, alpha: 1) : .white }))
                            .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                            .matchedGeometryEffect(id: "zoneHighlight", in: highlight)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("zoneSwitch.\(row.zone.id)")
            .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
        }
    }
}
