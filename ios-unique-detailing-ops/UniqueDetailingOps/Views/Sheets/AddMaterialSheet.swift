import SwiftUI

/// Picks a warehouse position and writes it off against the job.
struct AddMaterialSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let jobID: UUID

    @State private var selectedItemID: UUID?
    @State private var quantityText: String = ""
    @State private var search: String = ""

    private var filteredItems: [InventoryItem] {
        guard !search.trimmingCharacters(in: .whitespaces).isEmpty else { return store.inventory }
        return store.inventory.filter { $0.name.localizedStandardContains(search) }
    }

    private var selectedItem: InventoryItem? {
        guard let selectedItemID else { return nil }
        return store.inventoryItem(id: selectedItemID)
    }

    private var quantity: Double {
        Double(quantityText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private var canSave: Bool {
        guard let selectedItem else { return false }
        return quantity > 0 && quantity <= selectedItem.quantity
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        if let selectedItem {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionHeader(title: L10n.t("Kiekis", "Quantity", "Количество"), trailing: L10n.t("Likutis: \(selectedItem.quantityText)", "In stock: \(selectedItem.quantityText)", "Остаток: \(selectedItem.quantityText)"))
                                HStack(spacing: 10) {
                                    TextField("0", text: $quantityText)
                                        .keyboardType(.decimalPad)
                                        .font(.system(size: 24, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(Theme.textPrimary)
                                        .padding(.horizontal, 14)
                                        .frame(height: 54)
                                        .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                                    Text(selectedItem.unit)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(Theme.textSecondary)
                                        .frame(width: 44)
                                }
                                if quantity > selectedItem.quantity {
                                    Text(L10n.t("Sandėlyje nepakanka likučio", "Not enough in stock", "На складе недостаточно остатка"))
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(Theme.accent)
                                }
                            }
                            .brandCard()
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: L10n.t("Sandėlio pozicija", "Stock item", "Позиция со склада"))
                            ForEach(filteredItems) { item in
                                Button {
                                    selectedItemID = item.id
                                    UISelectionFeedbackGenerator().selectionChanged()
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: selectedItemID == item.id ? "largecircle.fill.circle" : "circle")
                                            .font(.system(size: 18))
                                            .foregroundStyle(selectedItemID == item.id ? Theme.accent : Theme.textTertiary)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.name)
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundStyle(Theme.textPrimary)
                                            Text(item.subtitle)
                                                .font(.system(size: 12))
                                                .foregroundStyle(Theme.textSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Text(item.quantityText)
                                            .font(.system(size: 13, weight: .medium))
                                            .monospacedDigit()
                                            .foregroundStyle(item.isLow ? Theme.accent : Theme.textSecondary)
                                    }
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 12)
                                    .background(
                                        selectedItemID == item.id ? Theme.surfaceElevated : Theme.surface,
                                        in: .rect(cornerRadius: Theme.controlRadius)
                                    )
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(title: L10n.t("Nurašyti medžiagą", "Write off material", "Списать материал"), systemImage: "arrow.down.circle", isEnabled: canSave) {
                        guard let selectedItem else { return }
                        store.addMaterial(jobID: jobID, item: selectedItem, quantity: quantity)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .searchable(text: $search, prompt: L10n.t("Paieška sandėlyje", "Search stock", "Поиск по складу"))
            .navigationTitle(L10n.t("Medžiagos", "Materials", "Материалы"))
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
}
