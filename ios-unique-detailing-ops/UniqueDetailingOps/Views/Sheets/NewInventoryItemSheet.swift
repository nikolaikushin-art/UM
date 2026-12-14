import SwiftUI

/// Adds a new position to the warehouse, or edits an existing one.
///
/// One form serves both so the fields can never drift apart between creating
/// and correcting a position.
struct NewInventoryItemSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// When present the sheet edits this position instead of creating a new one.
    var editing: InventoryItem?

    @State private var name: String = ""
    @State private var subtitle: String = ""
    @State private var category: InventoryCategory = .chemicals
    @State private var unit: String = L10n.t("l", "l", "л")
    @State private var quantityText: String = ""
    @State private var capacityText: String = ""
    @State private var thresholdText: String = ""
    @State private var priceText: String = ""
    @State private var supplier: String = ""
    @State private var supplierEmail: String = ""
    /// Held until save, because a brand-new position has no id to attach a file to yet.
    @State private var pendingPhoto: Data?
    @State private var isRemovingPhoto: Bool = false
    @State private var isCapturingPhoto: Bool = false

    private let units: [String] = [L10n.t("l", "l", "л"), L10n.t("ml", "ml", "мл"), L10n.t("vnt.", "pcs", "шт"), L10n.t("kg", "kg", "кг"), L10n.t("m", "m", "м")]

    private var isEditing: Bool { editing != nil }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && (Double(quantityText.replacingOccurrences(of: ",", with: ".")) ?? 0) >= 0
            && (Double(capacityText.replacingOccurrences(of: ",", with: ".")) ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Pozicija", "Item", "Позиция"))
                            input(title: L10n.t("Pavadinimas", "Name", "Название"), text: $name, placeholder: L10n.t("Vaškas Carbon Wax", "Carbon Wax", "Воск Carbon Wax"))
                            input(title: L10n.t("Aprašymas", "Description", "Описание"), text: $subtitle, placeholder: L10n.t("Apsauginis vaškas, premium", "Protective wax, premium", "Защитный воск, премиум"))
                        }
                        .brandCard()

                        photoCard

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Kategorija", "Category", "Категория"))
                            Picker(L10n.t("Kategorija", "Category", "Категория"), selection: $category) {
                                ForEach(InventoryCategory.allCases) { option in
                                    Text(option.title).tag(option)
                                }
                            }
                            .pickerStyle(.segmented)

                            HStack {
                                Text(L10n.t("Vienetas", "Unit", "Единица"))
                                    .font(.system(size: 14))
                                    .foregroundStyle(Theme.textSecondary)
                                Spacer()
                                Picker(L10n.t("Vienetas", "Unit", "Единица"), selection: $unit) {
                                    ForEach(units, id: \.self) { value in
                                        Text(value).tag(value)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(Theme.accent)
                            }
                        }
                        .brandCard()

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Likučiai", "Stock", "Остатки"))
                            numberInput(title: L10n.t("Dabartinis likutis", "Current stock", "Текущий остаток"), text: $quantityText, placeholder: "1.2")
                            numberInput(title: L10n.t("Norma (pilnas kiekis)", "Target (full stock)", "Норма (полный объём)"), text: $capacityText, placeholder: "2")
                            numberInput(title: L10n.t("Riba „mažai“", "“Low” threshold", "Порог «мало»"), text: $thresholdText, placeholder: "0.5")
                            numberInput(title: L10n.t("Vieneto kaina, €", "Unit price, €", "Цена за единицу, €"), text: $priceText, placeholder: "12,50")
                        }
                        .brandCard()

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Tiekėjas", "Supplier", "Поставщик"))
                            LabeledTextField(title: L10n.t("Įmonė", "Company", "Компания"), placeholder: "UAB „…“", text: $supplier)
                            LabeledTextField(title: L10n.t("El. paštas užsakymams", "Order e-mail", "Почта для заказов"), placeholder: "uzsakymai@tiekejas.lt", text: $supplierEmail, isEmail: true)
                        }
                        .brandCard()
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(
                        title: isEditing ? L10n.t("Išsaugoti", "Save", "Сохранить") : L10n.t("Pridėti poziciją", "Add item", "Добавить позицию"),
                        systemImage: isEditing ? "checkmark" : "plus.circle.fill",
                        isEnabled: canSave
                    ) {
                        save()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(isEditing ? L10n.t("Redaguoti poziciją", "Edit item", "Изменить позицию") : L10n.t("Nauja pozicija", "New item", "Новая позиция"))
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
        .onAppear(perform: loadForEditing)
        .fullScreenCover(isPresented: $isCapturingPhoto) {
            CameraCaptureView { data in
                pendingPhoto = data
                isRemovingPhoto = false
            }
            .ignoresSafeArea()
        }
    }

    // MARK: - Photo

    /// Existing photo on disk, unless the user just replaced or cleared it.
    private var savedPhotoURL: URL? {
        guard !isRemovingPhoto, pendingPhoto == nil, let editing else { return nil }
        return store.inventoryPhotoURL(editing)
    }

    private var hasPhoto: Bool { pendingPhoto != nil || savedPhotoURL != nil }

    private var photoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Prekės nuotrauka", "Item photo", "Фото товара"))

            if let pendingPhoto, let image = UIImage(data: pendingPhoto) {
                photoFrame(Image(uiImage: image))
            } else if let savedPhotoURL {
                AsyncImage(url: savedPhotoURL) { image in
                    photoFrame(image)
                } placeholder: {
                    Color(Theme.surfaceElevated)
                        .frame(height: 180)
                        .clipShape(.rect(cornerRadius: Theme.controlRadius))
                        .overlay { ProgressView().tint(Theme.textSecondary) }
                }
            } else {
                Color(Theme.surfaceElevated)
                    .frame(height: 120)
                    .clipShape(.rect(cornerRadius: Theme.controlRadius))
                    .overlay {
                        VStack(spacing: 6) {
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 22))
                                .foregroundStyle(Theme.textTertiary)
                            Text(L10n.t("Nuotrauka nepridėta", "No photo added", "Фото не добавлено"))
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
            }

            HStack(spacing: 10) {
                Button {
                    isCapturingPhoto = true
                } label: {
                    Label(
                        hasPhoto ? L10n.t("Pakeisti", "Replace", "Заменить") : L10n.t("Pridėti nuotrauką", "Add photo", "Добавить фото"),
                        systemImage: hasPhoto ? "arrow.triangle.2.circlepath.camera" : "camera"
                    )
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                }
                .buttonStyle(.pressable)

                if hasPhoto {
                    Button(role: .destructive) {
                        pendingPhoto = nil
                        isRemovingPhoto = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 52, height: 44)
                            .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(L10n.t("Pašalinti prekės nuotrauką", "Remove item photo", "Удалить фото товара"))
                }
            }
        }
        .brandCard()
    }

    private func photoFrame(_ image: Image) -> some View {
        Color(Theme.surfaceElevated)
            .frame(height: 180)
            .overlay {
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .allowsHitTesting(false)
            }
            .clipShape(.rect(cornerRadius: Theme.controlRadius))
    }

    private func loadForEditing() {
        guard let editing, name.isEmpty else { return }
        name = editing.name
        subtitle = editing.subtitle
        category = editing.category
        unit = editing.unit
        quantityText = trimmedNumber(editing.quantity)
        capacityText = trimmedNumber(editing.capacity)
        thresholdText = trimmedNumber(editing.lowThreshold)
        priceText = Formatters.moneyInput(editing.pricePerUnit)
        supplier = editing.supplier ?? ""
        supplierEmail = editing.supplierEmail ?? ""
    }

    private func trimmedNumber(_ value: Double) -> String {
        let rounded = value.rounded()
        return abs(value - rounded) < 0.01 ? "\(Int(rounded))" : String(format: "%.1f", value)
    }

    private func input(title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            TextField(placeholder, text: text)
                .font(.system(size: 16))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
        }
    }

    private func numberInput(
        title: String,
        text: Binding<String>,
        placeholder: String,
        isInteger: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            TextField(placeholder, text: text)
                .keyboardType(isInteger ? .numberPad : .decimalPad)
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
        }
    }

    private func save() {
        func number(_ text: String) -> Double {
            Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
        }

        let capacity = number(capacityText)
        let quantity = number(quantityText)
        // Editing keeps the original id so the movement history stays attached.
        var item = editing ?? InventoryItem(
            name: "",
            subtitle: "",
            category: category,
            unit: unit,
            quantity: 0,
            capacity: 0,
            lowThreshold: 0,
            pricePerUnit: 0
        )
        item.name = name.trimmingCharacters(in: .whitespaces)
        item.subtitle = subtitle.trimmingCharacters(in: .whitespaces)
        item.category = category
        item.unit = unit
        item.quantity = quantity
        item.capacity = max(capacity, quantity)
        item.lowThreshold = number(thresholdText) > 0 ? number(thresholdText) : capacity * 0.25
        item.pricePerUnit = max(Formatters.parseMoney(priceText) ?? 0, 0)
        item.supplier = supplier.trimmingCharacters(in: .whitespaces)
        item.supplierEmail = supplierEmail.trimmingCharacters(in: .whitespaces)

        if isEditing {
            store.updateInventoryItem(item)
        } else {
            store.addInventoryItem(item)
        }

        // The position exists now, so the image has something to attach to.
        if let pendingPhoto {
            store.setInventoryPhoto(itemID: item.id, data: pendingPhoto)
        } else if isRemovingPhoto {
            store.removeInventoryPhoto(itemID: item.id)
        }

        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
