import SwiftUI

/// Warehouse content, pushed from the Studio tab: stock levels, low-stock
/// alerts, write-offs, restocking and a one-tap supplier order for everything
/// that is running out. On tablets the stock list keeps a left column and the
/// selected position opens beside it.
struct InventoryView: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    @Environment(\.isWideLayout) private var isWideLayout

    @State private var search: String = ""
    @State private var category: InventoryCategory?
    @State private var sheetItemID: UUID?
    @State private var isAddingItem: Bool = false
    @State private var editingItem: InventoryItem?
    @State private var isShowingNotifications: Bool = false
    @State private var supplierOrders: [SupplierOrder]?

    private var filteredItems: [InventoryItem] {
        store.inventory.filter { item in
            let matchesCategory = category == nil || item.category == category
            let query = search.trimmingCharacters(in: .whitespaces)
            let matchesSearch = query.isEmpty
                || item.name.localizedStandardContains(query)
                || item.subtitle.localizedStandardContains(query)
            return matchesCategory && matchesSearch
        }
    }

    var body: some View {
        Group {
            if isWideLayout {
                splitLayout
            } else {
                stockList(isCompact: true)
            }
        }
        .background(Theme.canvas)
        .searchable(text: $search, prompt: L10n.t("Paieška sandėlyje…", "Search stock…", "Поиск по складу…"))
        .toolbar {
            BrandToolbar(
                isShowingNotifications: $isShowingNotifications,
                onAdd: store.can(.inventoryManage) ? { isAddingItem = true } : nil
            )
        }
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isAddingItem) {
            NewInventoryItemSheet()
        }
        .sheet(item: $editingItem) { item in
            NewInventoryItemSheet(editing: item)
        }
        .sheet(isPresented: $isShowingNotifications) {
            NotificationsSheet()
        }
        .sheet(item: $sheetItemID) { itemID in
            InventoryDetailSheet(itemID: itemID)
        }
        .sheet(isPresented: Binding(
            get: { supplierOrders != nil },
            set: { if !$0 { supplierOrders = nil } }
        )) {
            SupplierOrdersSheet(orders: supplierOrders ?? [])
        }
        .onAppear(perform: syncWidePanelSelection)
        .onChange(of: isWideLayout) { _, _ in syncWidePanelSelection() }
        .onChange(of: filteredItems.map(\.id)) { _, _ in syncWidePanelSelection() }
    }

    // MARK: - Layouts

    /// Tablet: stock list on the left, the selected position's workspace on the right.
    private var splitLayout: some View {
        GeometryReader { proxy in
            let columnWidth = min(max(proxy.size.width * 0.34, 330), 430)

            HStack(spacing: 0) {
                stockList(isCompact: false)
                    .frame(width: columnWidth)

                Rectangle()
                    .fill(Theme.divider)
                    .frame(width: 1)
                    .frame(maxHeight: .infinity)

                Group {
                    if let itemID = router.inventorySelection, store.inventoryItem(id: itemID) != nil {
                        InventoryDetailContent(itemID: itemID)
                            .id(itemID)
                    } else {
                        EmptyStateView(
                            systemImage: "hand.tap",
                            title: L10n.t("Pasirinkite poziciją", "Select an item", "Выберите позицию"),
                            message: L10n.t("Atidarykite poziciją kairėje, kad nurašytumėte ar papildytumėte likutį.", "Open an item on the left to write off or top up stock.", "Откройте позицию слева, чтобы списать или пополнить остаток.")
                        )
                        .frame(maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func stockList(isCompact: Bool) -> some View {
        ZStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        TopAnchor()

                        summaryHeader
                        categoryBar

                        if filteredItems.isEmpty {
                            EmptyStateView(
                                systemImage: "shippingbox",
                                title: L10n.t("Nieko nerasta", "Nothing found", "Ничего не найдено"),
                                message: L10n.t("Pakeiskite kategoriją arba paieškos užklausą.", "Change the category or search query.", "Измените категорию или поисковый запрос.")
                            )
                        } else {
                            ForEach(filteredItems) { item in
                                Button {
                                    open(item)
                                } label: {
                                    InventoryRow(item: item)
                                        .overlay {
                                            if !isCompact && router.inventorySelection == item.id {
                                                RoundedRectangle(cornerRadius: Theme.cardRadius)
                                                    .strokeBorder(Theme.accent, lineWidth: 1.5)
                                            }
                                        }
                                }
                                .buttonStyle(.pressable)
                                .contextMenu {
                                    // Masters read stock but never change it, so the
                                    // menu is absent for them rather than disabled.
                                    if store.can(.inventoryManage) {
                                        Button {
                                            editingItem = item
                                        } label: {
                                            Label(L10n.t("Redaguoti poziciją", "Edit item", "Изменить позицию"), systemImage: "square.and.pencil")
                                        }
                                        Button {
                                            store.restock(
                                                itemID: item.id,
                                                quantity: max(item.capacity - item.quantity, 1),
                                                reason: L10n.t("Papildymas rankiniu būdu", "Manual top-up", "Пополнение вручную")
                                            )
                                        } label: {
                                            Label(L10n.t("Papildyti iki normos", "Top up to target", "Пополнить до нормы"), systemImage: "arrow.up.circle")
                                        }
                                        Button(role: .destructive) {
                                            store.deleteInventoryItem(id: item.id)
                                        } label: {
                                            Label(L10n.t("Pašalinti poziciją", "Delete item", "Удалить позицию"), systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }

                        if !store.movements.isEmpty && isCompact {
                            movementsCard
                        }
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                    .readablePageWidth(isCompact ? 720 : .infinity)
                }
                .onChange(of: router.scrollSignal) { _, _ in
                    guard router.selection == .studio else { return }
                    withAnimation(.easeInOut(duration: 0.3)) {
                        proxy.scrollTo(TabRouter.topAnchor, anchor: .top)
                    }
                }
            }

        }
        .background(Theme.canvas)
        // Inset, not overlay: the order bar's measured height joins the scroll
        // view's own inset so the last stock position stays reachable.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Only shown when there is something to order. A permanently visible
            // "Stock is fine" button is a disabled control that can never be
            // used — the summary above already reports that state.
            if !store.lowStockItems.isEmpty, store.can(.inventoryManage) {
                PrimaryActionButton(title: L10n.t("Užsakyti eksploatacines medžiagas", "Order consumables", "Заказать расходники"), systemImage: "cart.fill") {
                    supplierOrders = store.reorderLowStock()
                }
                .padding(.horizontal, isCompact ? 30 : 20)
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
    }

    private func open(_ item: InventoryItem) {
        if isWideLayout {
            withAnimation(.easeInOut(duration: 0.2)) {
                router.inventorySelection = item.id
            }
        } else {
            sheetItemID = item.id
        }
    }

    /// Keeps the tablet panel pointed at a position that still exists.
    private func syncWidePanelSelection() {
        guard isWideLayout else { return }
        if let current = router.inventorySelection, store.inventoryItem(id: current) != nil { return }
        router.inventorySelection = filteredItems.first?.id ?? store.inventory.first?.id
    }

    private var summaryHeader: some View {
        HStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(Theme.textSecondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("Pozicijų: \(store.inventory.count)", "\(store.inventory.count) items", "\(store.inventory.count) позиции"))
                        .font(.system(size: 17, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                    Text(L10n.t("Iš viso sandėlyje", "Total in stock", "Всего на складе"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(Theme.divider)
                .frame(width: 1, height: 36)
                .padding(.horizontal, 12)

            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(store.lowStockItems.isEmpty ? Theme.success : Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("Baigiasi: \(store.lowStockItems.count)", "\(store.lowStockItems.count) running out", "\(store.lowStockItems.count) заканчиваются"))
                        .font(.system(size: 17, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                    Text(L10n.t("Reikia papildyti", "Need restocking", "Требуют пополнения"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: L10n.t("Visi", "All", "Все"), isSelected: category == nil) { category = nil }
                ForEach(InventoryCategory.allCases) { option in
                    chip(title: option.title, isSelected: category == option) { category = option }
                }
            }
        }
        .contentMargins(.horizontal, 0)
    }

    private func chip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { action() }
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isSelected ? .white : Theme.textSecondary)
                .padding(.horizontal, 16)
                .frame(height: 36)
                .background(isSelected ? Theme.accent : Theme.surface, in: Capsule())
                .overlay {
                    if !isSelected {
                        Capsule().strokeBorder(Theme.divider, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.pressable)
    }

    private var movementsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Sandėlio judėjimas", "Stock movement", "Движение по складу"), trailing: L10n.t("paskutiniai \(min(store.movements.count, 6))", "last \(min(store.movements.count, 6))", "последние \(min(store.movements.count, 6))"))
            VStack(spacing: 0) {
                ForEach(Array(store.movements.prefix(6).enumerated()), id: \.element.id) { index, movement in
                    HStack(spacing: 12) {
                        Image(systemName: movement.kind == .issued ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(movement.kind == .issued ? Theme.accent : Theme.success)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(movement.itemName)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Text("\(movement.kind.title) · \(movement.reason)")
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.textTertiary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text("\(movement.kind == .issued ? "−" : "+")\(formatted(movement.quantity)) \(movement.unit)")
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(movement.kind == .issued ? Theme.accent : Theme.success)
                    }
                    .padding(.vertical, 9)
                    if index < min(store.movements.count, 6) - 1 {
                        Divider().background(Theme.divider)
                    }
                }
            }
        }
        .brandCard()
    }

    private func formatted(_ value: Double) -> String {
        let rounded = value.rounded()
        return abs(value - rounded) < 0.01 ? "\(Int(rounded))" : String(format: "%.1f", value)
    }
}

/// One warehouse position with its fill bar and low-stock flag.
private struct InventoryRow: View {
    @Environment(AppStore.self) private var store

    let item: InventoryItem

    /// The product photo when one exists, otherwise the category glyph.
    @ViewBuilder
    private var thumbnail: some View {
        if let url = store.inventoryPhotoURL(item) {
            Color(Theme.surfaceElevated)
                .frame(width: 54, height: 54)
                .overlay {
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        ProgressView()
                            .tint(Theme.textTertiary)
                            .controlSize(.small)
                    }
                    .allowsHitTesting(false)
                }
                .clipShape(.rect(cornerRadius: 12))
        } else {
            Image(systemName: symbol)
                .font(.system(size: 20))
                .foregroundStyle(item.isLow ? Theme.accent : Theme.textSecondary)
                .frame(width: 54, height: 54)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: 12))
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            thumbnail

            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        Text(item.subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(item.quantityText)
                            .font(.system(size: 15, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.textPrimary)
                        if item.isLow {
                            Text(L10n.t("Mažai!", "Low!", "Мало!"))
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Theme.accent, in: Capsule())
                        }
                    }
                }

                HStack(spacing: 8) {
                    BrandProgressBar(
                        value: item.fillRatio,
                        height: 5,
                        tint: item.isLow ? Theme.accent : Theme.success
                    )
                    Text("\(Int(item.fillRatio * 100))%")
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textTertiary)
                        .frame(width: 34, alignment: .trailing)
                }
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
                .padding(.top, 18)

        }
        .brandCard()
    }

    private var symbol: String {
        switch item.category {
        case .chemicals: return "drop.fill"
        case .polish: return "sparkles"
        case .consumables: return "square.stack.3d.up.fill"
        case .equipment: return "wrench.and.screwdriver.fill"
        }
    }
}

extension UUID: @retroactive Identifiable {
    public var id: UUID { self }
}


/// The prepared supplier orders: one e-mail per supplier, opened in the user's
/// own Mail app. Nothing is sent without the manager pressing Send there.
struct SupplierOrdersSheet: View {
    let orders: [SupplierOrder]
    @Environment(\.dismiss) private var dismiss
    @State private var copied: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(L10n.t(
                        "Laiškai paruošti pagal trūkstamas pozicijas. Peržiūrėkite ir išsiųskite iš savo pašto.",
                        "E-mails are prepared from the items running low. Review and send them from your mail app.",
                        "Письма подготовлены по заканчивающимся позициям. Проверьте и отправьте из своей почты."
                    ))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)

                    ForEach(orders) { order in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(order.supplier)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(order.email.isEmpty ? L10n.t("El. paštas nenurodytas", "No e-mail set", "Почта не указана") : order.email)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                            ForEach(order.lines, id: \.self) { line in
                                HStack {
                                    Text(line.name)
                                        .font(.system(size: 13))
                                        .foregroundStyle(Theme.textSecondary)
                                        .lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text("\(Formatters.decimal(line.amount)) \(line.unit)")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                }
                            }
                            if let url = order.mailtoURL {
                                Link(destination: url) {
                                    Label(L10n.t("Atidaryti laišką", "Open e-mail", "Открыть письмо"), systemImage: "envelope.fill")
                                        .font(.system(size: 15, weight: .semibold))
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .foregroundStyle(.white)
                                        .background(Theme.accent, in: .rect(cornerRadius: 12))
                                }
                            }
                            Button {
                                UIPasteboard.general.string = order.body
                                copied = order.id
                            } label: {
                                Text(copied == order.id ? L10n.t("Nukopijuota", "Copied", "Скопировано") : L10n.t("Kopijuoti tekstą", "Copy text", "Копировать текст"))
                                    .font(.system(size: 14, weight: .semibold))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .foregroundStyle(Theme.textPrimary)
                                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                        .brandCard()
                    }
                }
                .padding(Theme.gutter)
            }
            .background(Theme.canvas)
            .navigationTitle(L10n.t("Užsakymai tiekėjams", "Supplier orders", "Заказы поставщикам"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.t("Uždaryti", "Close", "Закрыть")) { dismiss() }
                }
            }
        }
    }
}
