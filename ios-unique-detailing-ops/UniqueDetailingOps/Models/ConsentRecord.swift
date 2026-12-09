import Foundation

/// Consent given by a staff member, tied to the exact version of the document
/// they saw. Nothing is pre-checked and every grant/revoke is timestamped.
nonisolated struct ConsentRecord: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var accountEmail: String
    var type: ConsentType
    var policyVersion: String
    var grantedAt: Date = Date()
    var revokedAt: Date?
    /// Where the consent was collected, e.g. "sign_in" or "settings".
    var source: String = "sign_in"

    var isActive: Bool { revokedAt == nil }

    nonisolated init(
        id: UUID = UUID(),
        accountEmail: String,
        type: ConsentType,
        policyVersion: String,
        grantedAt: Date = Date(),
        revokedAt: Date? = nil,
        source: String = "sign_in"
    ) {
        self.id = id
        self.accountEmail = accountEmail
        self.type = type
        self.policyVersion = policyVersion
        self.grantedAt = grantedAt
        self.revokedAt = revokedAt
        self.source = source
    }
}

/// Separate legal bases are kept separate — never merged into one checkbox.
nonisolated enum ConsentType: String, Codable, CaseIterable, Sendable, Hashable {
    case personalData
    case notifications
    case analytics

    var title: String {
        switch self {
        case .personalData: return L10n.t("Asmens duomenų tvarkymas", "Personal data processing", "Обработка персональных данных")
        case .notifications: return L10n.t("Darbo pranešimai", "Work notifications", "Рабочие уведомления")
        case .analytics: return L10n.t("Nuasmeninta naudojimo statistika", "Anonymised usage statistics", "Обезличенная статистика использования")
        }
    }

    var explanation: String {
        switch self {
        case .personalData:
            return L10n.t("Būtina darbui sistemoje: užsakymų, klientų ir pamainų apskaita.", "Required to work in the system: orders, clients and shifts.", "Необходимо для работы в системе: учёт заказов, клиентов и смен.")
        case .notifications:
            return L10n.t("Priminimai apie rezervacijas, paruoštus automobilius ir sandėlio likučius.", "Reminders about bookings, cars ready and stock levels.", "Напоминания о записях, готовности авто и остатках на складе.")
        case .analytics:
            return L10n.t("Padeda tobulinti programėlę. Asmens duomenys neperduodami.", "Helps improve the app. No personal data is shared.", "Помогает улучшать приложение. Персональные данные не передаются.")
        }
    }

    /// Without this one the app cannot be used at all.
    var isRequired: Bool { self == .personalData }
}
