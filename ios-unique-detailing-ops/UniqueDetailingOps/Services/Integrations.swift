import Foundation

// MARK: - Payments

/// Payment lifecycle. The offline cash desk jumps straight to `.paid`; an online
/// acquirer (Paysera, Montonio, Stripe) walks the full path and only the
/// server-side webhook may move a payment to `.paid`.
nonisolated enum PaymentStatus: String, Codable, CaseIterable, Sendable, Hashable {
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

nonisolated struct PaymentRequest: Sendable, Hashable {
    let orderID: UUID
    let amount: Int
    let method: PaymentMethod
    let description: String
    /// Protects against double charges when a button is tapped twice or a
    /// request is retried after a timeout.
    let idempotencyKey: String
}

nonisolated struct PaymentAuthorization: Sendable, Hashable {
    let externalID: String
    let status: PaymentStatus
    let provider: String
    /// Set by online providers that need the client to complete a hosted form.
    let confirmationURL: URL?
}

/// Swappable acquiring backend. The app never talks to a bank directly and
/// never stores card data — an online provider returns a hosted confirmation
/// URL and the final state always arrives from the server webhook.
nonisolated protocol PaymentProvider: Sendable {
    var displayName: String { get }
    var isOnline: Bool { get }
    var supportsRefund: Bool { get }
    func authorize(_ request: PaymentRequest) throws -> PaymentAuthorization
    func refund(externalID: String, amount: Int, idempotencyKey: String) throws -> PaymentAuthorization
}

/// Cash desk at the studio: card terminal, cash, bank transfer. The money is
/// taken at the counter, the app only records the fact.
nonisolated struct CashDeskProvider: PaymentProvider {
    var displayName: String { L10n.t("Studijos kasa", "Studio till", "Касса студии") }
    let isOnline = false
    let supportsRefund = true

    func authorize(_ request: PaymentRequest) throws -> PaymentAuthorization {
        PaymentAuthorization(
            externalID: "CASH-\(request.idempotencyKey.prefix(8).uppercased())",
            status: .paid,
            provider: displayName,
            confirmationURL: nil
        )
    }

    func refund(externalID: String, amount: Int, idempotencyKey: String) throws -> PaymentAuthorization {
        PaymentAuthorization(
            externalID: externalID,
            status: .refunded,
            provider: displayName,
            confirmationURL: nil
        )
    }
}

// MARK: - Messaging

nonisolated enum MessageChannel: String, Sendable {
    case email
    case sms
}

/// Outgoing operational messages: invoice, receipt, booking confirmation.
/// The app builds the text, the transport is replaceable (an EU SMTP
/// provider, Messente / Infobip). Messenger channels are deliberately out of scope.
nonisolated protocol MessageTransport: Sendable {
    var channel: MessageChannel { get }
    var displayName: String { get }
    /// Returns a URL the UI can open, or nil when the transport sends server-side.
    func composeURL(to recipient: String, subject: String, body: String) -> URL?
}

/// Version 1 transport: hands the prepared letter to the system mail client on
/// the device. No mail server credentials ever live inside the app.
nonisolated struct SystemMailTransport: MessageTransport {
    let channel: MessageChannel = .email
    var displayName: String { L10n.t("Įrenginio paštas", "Device mail", "Почта устройства") }

    func composeURL(to recipient: String, subject: String, body: String) -> URL? {
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&?=+"))
        let encodedSubject = subject.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        let encodedBody = body.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        let address = recipient.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        return URL(string: "mailto:\(address)?subject=\(encodedSubject)&body=\(encodedBody)")
    }
}

// MARK: - Sync

/// Where the studio's data physically lives. Version 1 keeps everything on the
/// device under iOS file protection; the production target is an EU-hosted
/// PostgreSQL behind an authenticated API. The app talks to this protocol only,
/// so swapping the backend never touches the screens.
nonisolated protocol OperationsBackend: Sendable {
    var displayName: String { get }
    var isRemote: Bool { get }
    /// Human-readable data residency statement shown in the app's Security screen.
    var dataResidency: String { get }
}

nonisolated struct OnDeviceBackend: OperationsBackend {
    var displayName: String { L10n.t("Vietinė įrenginio saugykla", "Local device storage", "Локальное хранилище устройства") }
    let isRemote = false
    var dataResidency: String { L10n.t("Duomenys saugomi įrenginyje (iOS Data Protection, sesija — Keychain); įjungus sinchronizavimą — ir studijos serveryje.", "Data is kept on the device (iOS Data Protection, session in the Keychain); with sync turned on, also on the studio's own server.", "Данные хранятся на устройстве (iOS Data Protection, сессия — в Keychain); при включённой синхронизации — также на сервере студии.") }
}
