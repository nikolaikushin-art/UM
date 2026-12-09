import SwiftUI

/// Stock position detail: adjust remaining quantity, restock, write off.
/// Presented as a sheet on iPhone and embedded as the right-hand panel on iPad.
struct InventoryDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    let itemID: UUID

    var body: some View {
        NavigationStack {
            InventoryDetailContent(itemID: itemID)
                .navigationTitle(L10n.t("Sandėlio pozicija", "Stock item", "Позиция склада"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(L10n.t("Uždaryti", "Close", "Закрыть")) { dismiss() }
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

/// The position workspace itself, free of any presentation chrome.
struct InventoryDetailContent: View {
    @Environment(AppStore.self) private var store

    let itemID: UUID

    @State private var amountText: String = ""

    private var item: InventoryItem? { store.inventoryItem(id: itemID) }

    private var amount: Double {
        Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()

            if let item {
                ScrollView {
                    VStack(spacing: 14) {
                        summaryCard(item)
                        movementCard(item)

                        let itemMovements = store.movements.filter { $0.itemName == item.name }
                        if !itemMovements.isEmpty {
                            historyCard(itemMovements)
                        }
                    }
                    .padding(Theme.gutter)
                    .readablePageWidth()
                }
                .scrollDismissesKeyboard(.interactively)
            } else {
                EmptyStateView(
                    systemImage: "shippingbox",
                    title: L10n.t("Pozicija pašalinta", "Item removed", "Позиция удалена"),
                    message: L10n.t("Ši pozicija sandėlyje nebėra apskaitoma.", "This item is no longer on the stock list.", "Эта позиция больше не числится на складе.")
                )
            }
        }
    }

    private func summaryCard(_ item: InventoryItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(item.subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                if item.isLow {
                    Text(L10n.t("Mažai!", "Low!", "Мало!"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Theme.accent, in: Capsule())
                }
            }

            HStack(spacing: 10) {
                BrandProgressBar(
                    value: item.fillRatio,
                    height: 7,
                    tint: item.isLow ? Theme.accent : Theme.success
                )
                Text("\(Int(item.fillRatio * 100))%")
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 40, alignment: .trailing)
            }

            HStack(spacing: 0) {
                stat(L10n.t("Likutis", "Balance", "Остаток"), item.quantityText)
                Rectangle().fill(Theme.divider).frame(width: 1, height: 28)
                stat(L10n.t("Norma", "Target", "Норма"), "\(formatted(item.capacity)) \(item.unit)")
                Rectangle().fill(Theme.divider).frame(width: 1, height: 28)
                stat(L10n.t("Kaina", "Price", "Цена"), "\(Formatters.money(item.pricePerUnit))/\(item.unit)")
            }
        }
        .brandCard()
    }

    private func movementCard(_ item: InventoryItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Judėjimas", "Movement", "Движение"))
            HStack(spacing: 10) {
                TextField("0", text: $amountText)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(height: 52)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                Text(item.unit)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 44)
            }

            HStack(spacing: 10) {
                actionButton(
                    title: L10n.t("Nurašyti", "Write off", "Списать"),
                    systemImage: "arrow.down.circle",
                    tint: Theme.surfaceElevated,
                    isEnabled: amount > 0 && amount <= item.quantity
                ) {
                    store.consumeStock(itemID: item.id, quantity: amount, reason: L10n.t("Rankinis nurašymas", "Manual write-off", "Ручное списание"))
                    amountText = ""
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
                actionButton(
                    title: L10n.t("Papildyti", "Top up", "Пополнить"),
                    systemImage: "arrow.up.circle",
                    tint: Theme.accent,
                    isEnabled: amount > 0
                ) {
                    store.restock(itemID: item.id, quantity: amount, reason: L10n.t("Gavimas", "Receipt", "Поступление"))
                    amountText = ""
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
            }
        }
        .brandCard()
    }

    private func historyCard(_ itemMovements: [StockMovement]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Istorija", "History", "История"))
            VStack(spacing: 0) {
                ForEach(Array(itemMovements.prefix(8).enumerated()), id: \.element.id) { index, movement in
                    HStack(spacing: 10) {
                        Text(movement.kind.title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                        Text(movement.reason)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                        Spacer()
                        Text("\(movement.kind == .issued ? "−" : "+")\(formatted(movement.quantity)) \(movement.unit)")
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(movement.kind == .issued ? Theme.accent : Theme.success)
                    }
                    .padding(.vertical, 9)
                    if index < min(itemMovements.count, 8) - 1 {
                        Divider().background(Theme.divider)
                    }
                }
            }
        }
        .brandCard()
    }

    private func stat(_ caption: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(caption)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
    }

    private func actionButton(
        title: String,
        systemImage: String,
        tint: Color,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                Text(title)
                    .font(.system(size: 15, weight: .bold))
            }
            .foregroundStyle(isEnabled ? .white : Theme.textTertiary)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(isEnabled ? tint : Theme.surfaceElevated, in: .rect(cornerRadius: 24))
        }
        .buttonStyle(.pressable)
        .disabled(!isEnabled)
    }

    private func formatted(_ value: Double) -> String {
        let rounded = value.rounded()
        return abs(value - rounded) < 0.01 ? "\(Int(rounded))" : String(format: "%.1f", value)
    }
}
