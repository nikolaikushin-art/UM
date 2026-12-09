import Foundation

/// Money received against an order. Payments are the single source of truth
/// for revenue — reports just sum them, there is no separate finance module.
///
/// A refund is stored as a linked payment with a negative amount, so the order
/// balance, the day's revenue and the audit trail all stay consistent without
/// anyone editing or deleting a historical record.
nonisolated struct Payment: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var jobID: UUID
    var amount: Int
    var method: PaymentMethod
    var note: String = ""
    var date: Date = Date()
    var receivedBy: String = ""
    var status: PaymentStatus = .paid
    /// Identifier returned by the acquiring provider (or the cash desk stub).
    var externalID: String = ""
    var provider: String = ""
    /// Guards against double charges on retries and double taps.
    var idempotencyKey: String = ""
    /// Set on refund records, pointing at the payment being returned.
    var refundOf: UUID?

    var isRefund: Bool { refundOf != nil }

    nonisolated init(
        id: UUID = UUID(),
        jobID: UUID,
        amount: Int,
        method: PaymentMethod,
        note: String = "",
        date: Date = Date(),
        receivedBy: String = "",
        status: PaymentStatus = .paid,
        externalID: String = "",
        provider: String = "",
        idempotencyKey: String = "",
        refundOf: UUID? = nil
    ) {
        self.id = id
        self.jobID = jobID
        self.amount = amount
        self.method = method
        self.note = note
        self.date = date
        self.receivedBy = receivedBy
        self.status = status
        self.externalID = externalID
        self.provider = provider
        self.idempotencyKey = idempotencyKey
        self.refundOf = refundOf
    }

    /// Tolerant decoding so records written by earlier builds keep loading
    /// after the schema grows — the local equivalent of a forward migration.
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        jobID = try container.decode(UUID.self, forKey: .jobID)
        amount = try container.decode(Int.self, forKey: .amount)
        method = try container.decode(PaymentMethod.self, forKey: .method)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        date = try container.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        receivedBy = try container.decodeIfPresent(String.self, forKey: .receivedBy) ?? ""
        status = try container.decodeIfPresent(PaymentStatus.self, forKey: .status) ?? .paid
        externalID = try container.decodeIfPresent(String.self, forKey: .externalID) ?? ""
        provider = try container.decodeIfPresent(String.self, forKey: .provider) ?? ""
        idempotencyKey = try container.decodeIfPresent(String.self, forKey: .idempotencyKey) ?? ""
        refundOf = try container.decodeIfPresent(UUID.self, forKey: .refundOf)
    }
}

nonisolated enum PaymentMethod: String, Codable, CaseIterable, Sendable, Hashable {
    case cash
    case card
    case transfer
    case online

    var title: String {
        switch self {
        case .cash: return L10n.t("Grynieji", "Cash", "Наличные")
        case .card: return L10n.t("Kortelė", "Card", "Карта")
        case .transfer: return L10n.t("Pavedimas", "Bank transfer", "Перевод")
        case .online: return L10n.t("Internetu", "Online", "Онлайн")
        }
    }

    var symbol: String {
        switch self {
        case .cash: return "banknote"
        case .card: return "creditcard"
        case .transfer: return "arrow.left.arrow.right"
        case .online: return "globe"
        }
    }
}
