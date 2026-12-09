import Foundation

/// A request from a data subject — the person whose data the studio holds.
/// Under the GDPR the operator must be able to show what was asked, by whom,
/// when, and how it ended. This record is that evidence.
nonisolated struct DataRequest: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var kind: DataRequestKind
    var subjectName: String
    var subjectID: UUID?
    var createdAt: Date = Date()
    var createdBy: String
    var status: DataRequestStatus = .received
    var resolvedAt: Date?
    var resolvedBy: String = ""
    var note: String = ""

    /// Statutory answer window. The operator gets a visible countdown instead
    /// of a silent deadline.
    static let responseWindowDays = 30

    var dueAt: Date {
        Calendar.current.date(byAdding: .day, value: Self.responseWindowDays, to: createdAt) ?? createdAt
    }

    var daysRemaining: Int {
        guard status != .completed, status != .rejected else { return 0 }
        let days = Calendar.current.dateComponents([.day], from: Date(), to: dueAt).day ?? 0
        return days
    }

    var isOverdue: Bool {
        status != .completed && status != .rejected && Date() > dueAt
    }
}

nonisolated enum DataRequestKind: String, Codable, CaseIterable, Sendable, Hashable {
    case access
    case correction
    case deletion
    case consentWithdrawal

    var title: String {
        switch self {
        case .access: return L10n.t("Pateikti duomenis", "Provide data", "Выдать данные")
        case .correction: return L10n.t("Ištaisyti duomenis", "Correct data", "Исправить данные")
        case .deletion: return L10n.t("Ištrinti duomenis", "Delete data", "Удалить данные")
        case .consentWithdrawal: return L10n.t("Atšaukti sutikimą", "Withdraw consent", "Отозвать согласие")
        }
    }

    var explanation: String {
        switch self {
        case .access:
            return L10n.t(
                "Klientas prašo visų studijos apie jį saugomų duomenų kopijos.", "The client asks for a copy of everything the studio holds about them.", "Клиент просит копию всего, что студия о нём хранит."
            )
        case .correction:
            return L10n.t(
                "Duomenys netikslūs ir turi būti ištaisyti.", "The data is inaccurate and must be corrected.", "Данные неточны и должны быть исправлены."
            )
        case .deletion:
            return L10n.t(
                "Klientas prašo ištrinti jo duomenis. Finansiniai įrašai saugomi pagal įstatymą, asmens duomenys nuasmeninami.", "The client asks for deletion. Financial records are retained by law; personal data is anonymised.", "Клиент просит удалить свои данные. Финансовые записи сохраняются по закону, персональные — обезличиваются."
            )
        case .consentWithdrawal:
            return L10n.t(
                "Klientas atšaukia anksčiau duotą sutikimą.", "The client withdraws a previously given consent.", "Клиент отзывает ранее данное согласие."
            )
        }
    }

    var symbol: String {
        switch self {
        case .access: return "square.and.arrow.up"
        case .correction: return "pencil"
        case .deletion: return "trash"
        case .consentWithdrawal: return "checkmark.seal.fill"
        }
    }
}

nonisolated enum DataRequestStatus: String, Codable, CaseIterable, Sendable, Hashable {
    case received
    case verifying
    case inProgress
    case completed
    case rejected

    var title: String {
        switch self {
        case .received: return L10n.t("Priimtas", "Received", "Принята")
        case .verifying: return L10n.t("Tapatybės tikrinimas", "Verifying identity", "Проверка личности")
        case .inProgress: return L10n.t("Vykdoma", "In progress", "В работе")
        case .completed: return L10n.t("Įvykdytas", "Completed", "Выполнена")
        case .rejected: return L10n.t("Atmestas", "Rejected", "Отклонена")
        }
    }

    var isOpen: Bool { self != .completed && self != .rejected }
}
