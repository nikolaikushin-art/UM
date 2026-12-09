enum PaymentStatus: String, Codable, CaseIterable, Sendable, Hashable {
    case created
    case pending
    case authorized
    case paid
    case failed
    case cancelled
    case refunded
    case partiallyRefunded
    case expired

    var title: String {
        switch self {
        case .created: return L10n.t("Sukurtas", "Created", "Создан")
        case .pending: return L10n.t("Laukia", "Waiting", "Ожидает")
        case .authorized: return L10n.t("Autorizuotas", "Authorised", "Авторизован")
        case .paid: return L10n.t("Apmokėtas", "Paid", "Оплачен")
        case .failed: return L10n.t("Klaida", "Error", "Ошибка")
        case .cancelled: return L10n.t("Atšauktas", "Cancelled", "Отменён")
        case .refunded: return L10n.t("Grąžintas", "Refunded", "Возвращён")
        case .partiallyRefunded: return L10n.t("Dalinis grąžinimas", "Partial refund", "Частичный возврат")
        case .expired: return L10n.t("Pasibaigęs", "Expired", "Истёк")
        }
    }

    /// Only these states count towards revenue and the order balance.
    var countsTowardsBalance: Bool {
        self == .paid || self == .partiallyRefunded || self == .authorized
    }
}
