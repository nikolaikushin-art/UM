import SwiftUI

/// Creates an incoming request: name, phone, car, service of interest, source
/// and an optional callback time. Deliberately six fields — no funnel, no stages.
struct AddLeadSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var fullName: String = ""
    @State private var phone: String = ""
    @State private var vehicleModel: String = ""
    @State private var serviceName: String = ""
    @State private var source: LeadSource = .phone
    @State private var hasCallback: Bool = false
    @State private var callbackAt: Date = Date().addingTimeInterval(3_600)
    @State private var note: String = ""

    private var canSave: Bool {
        !fullName.trimmingCharacters(in: .whitespaces).isEmpty
            && !phone.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        contactCard
                        interestCard
                        callbackCard
                        noteCard
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(title: L10n.t("Išsaugoti užklausą", "Save lead", "Сохранить заявку"), systemImage: "tray.and.arrow.down.fill", isEnabled: canSave) {
                        save()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Nauja užklausa", "New lead", "Новая заявка"))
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

    private var contactCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Klientas", "Client", "Клиент"))
            field(title: L10n.t("Vardas", "Name", "Имя"), text: $fullName, placeholder: L10n.t("Jonas Petraitis", "Jonas Petraitis", "Виктор Селезнёв"))
            field(title: L10n.t("Telefonas", "Phone", "Телефон"), text: $phone, placeholder: "+370 600 00000", keyboard: .phonePad)
        }
        .brandCard()
    }

    private var interestCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Domina", "Interested in", "Интерес"))

            field(title: L10n.t("Automobilis", "Car", "Автомобиль"), text: $vehicleModel, placeholder: "Range Rover Sport")

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("Paslauga", "Service", "Услуга"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Picker(L10n.t("Paslauga", "Service", "Услуга"), selection: $serviceName) {
                    Text(L10n.t("Nepasirinkta", "Not selected", "Не выбрана")).tag("")
                    ForEach(store.services) { service in
                        Text(service.name).tag(service.name)
                    }
                }
                .pickerStyle(.menu)
                .tint(Theme.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("Iš kur sužinojo", "Source", "Откуда узнал"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(LeadSource.allCases, id: \.self) { option in
                            Button {
                                source = option
                                UISelectionFeedbackGenerator().selectionChanged()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: option.symbol)
                                        .font(.system(size: 11))
                                    Text(option.title)
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .foregroundStyle(source == option ? .white : Theme.textSecondary)
                                .padding(.horizontal, 13)
                                .frame(height: 34)
                                .background(source == option ? Theme.accent : Theme.surfaceElevated, in: Capsule())
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                }
                .contentMargins(.horizontal, 0)
            }
        }
        .brandCard()
    }

    private var callbackCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Perskambinti", "Call back", "Перезвон"))

            Toggle(isOn: $hasCallback.animation(.easeInOut(duration: 0.2))) {
                Text(L10n.t("Sutarėme dėl skambučio laiko", "Agreed on a call time", "Договорились о времени звонка"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
            }
            .tint(Theme.accent)

            if hasCallback {
                DatePicker(L10n.t("Kada", "When", "Когда"), selection: $callbackAt)
                    .datePickerStyle(.compact)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textSecondary)
                    .tint(Theme.accent)
            }
        }
        .brandCard()
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Pastaba", "Note", "Заметка"))
            TextField(L10n.t("Pavyzdžiui: klausė apie dangos garantiją", "For example: asked about the coating warranty", "Например: спросил про гарантию покрытия"), text: $note, axis: .vertical)
                .lineLimit(2...4)
                .font(.system(size: 15))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
        }
        .brandCard()
    }

    private func field(
        title: String,
        text: Binding<String>,
        placeholder: String,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .font(.system(size: 16))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
        }
    }

    private func save() {
        store.addLead(Lead(
            fullName: fullName.trimmingCharacters(in: .whitespaces),
            phone: phone.trimmingCharacters(in: .whitespaces),
            vehicleModel: vehicleModel.trimmingCharacters(in: .whitespaces),
            serviceName: serviceName,
            source: source,
            callbackAt: hasCallback ? callbackAt : nil,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines)
        ))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
