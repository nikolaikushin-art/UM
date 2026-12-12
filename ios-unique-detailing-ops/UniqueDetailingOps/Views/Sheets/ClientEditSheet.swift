import SwiftUI

/// Create (no customer) or edit a client, with validation and a duplicate-phone check.
struct ClientEditSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let customer: Customer?
    var onCreated: (UUID) -> Void = { _ in }

    @State private var fullName: String
    @State private var phone: String
    @State private var email: String
    @State private var note: String
    @State private var error: String?

    init(customer: Customer? = nil, onCreated: @escaping (UUID) -> Void = { _ in }) {
        self.customer = customer
        self.onCreated = onCreated
        _fullName = State(initialValue: customer?.fullName ?? "")
        _phone = State(initialValue: customer?.phone ?? "")
        _email = State(initialValue: customer?.email ?? "")
        _note = State(initialValue: customer?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.t("Vardas, pavardė *", "Full name *", "Имя, фамилия *"), text: $fullName)
                        .textContentType(.name)
                    TextField(L10n.t("Telefonas *", "Phone *", "Телефон *"), text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    TextField(L10n.t("El. paštas", "Email", "Почта"), text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section(L10n.t("Pastaba", "Note", "Заметка")) {
                    TextField(L10n.t("Pastaba", "Note", "Заметка"), text: $note, axis: .vertical)
                        .lineLimit(2...6)
                }
                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .navigationTitle(customer == nil ? L10n.t("Naujas klientas", "New client", "Новый клиент") : L10n.t("Kliento duomenys", "Client data", "Данные клиента"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t("Uždaryti", "Close", "Закрыть")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(customer == nil ? L10n.t("Sukurti", "Create", "Создать") : L10n.t("Išsaugoti", "Save", "Сохранить")) { save() }
                }
            }
        }
    }

    private func save() {
        let name = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.count >= 2 else {
            error = L10n.t("Įveskite vardą ir pavardę.", "Enter the full name.", "Введите имя и фамилию.")
            return
        }
        let normalizedPhone: String
        let normalizedEmail: String
        do {
            normalizedPhone = try Validator.phone(phone)
            normalizedEmail = try Validator.email(email, required: false)
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? L10n.t("Patikrinkite laukus.", "Check the fields.", "Проверьте поля.")
            return
        }
        if let duplicate = store.customers.first(where: { $0.id != customer?.id && $0.phone == normalizedPhone }) {
            error = L10n.t("Šis numeris jau priklauso klientui \(duplicate.fullName).", "This number already belongs to \(duplicate.fullName).", "Этот номер уже у клиента \(duplicate.fullName).")
            return
        }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if var existing = customer {
            existing.fullName = name
            existing.phone = normalizedPhone
            existing.email = normalizedEmail
            existing.note = trimmedNote
            store.updateCustomer(existing)
            dismiss()
        } else {
            let created = store.addCustomer(Customer(fullName: name, phone: normalizedPhone, email: normalizedEmail, note: trimmedNote))
            dismiss()
            onCreated(created.id)
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
