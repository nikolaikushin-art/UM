import Foundation

nonisolated struct SMSMessage: Sendable, Hashable {
    let phone: String
    let text: String
    /// Prevents a retried request from sending (and billing) the same SMS twice.
    let idempotencyKey: String
}

nonisolated struct SMSDeliveryReceipt: Sendable, Hashable {
    let providerName: String
    let externalID: String
    let acceptedAt: Date
}

nonisolated enum SMSError: LocalizedError, Equatable {
    case providerUnavailable
    case invalidRecipient
    case quotaExceeded

    var errorDescription: String? {
        switch self {
        case .providerUnavailable:
            return L10n.t("SMS paslauga laikinai nepasiekiama", "The SMS service is temporarily unavailable", "Служба SMS временно недоступна")
        case .invalidRecipient:
            return L10n.t("Neteisingas telefono numeris", "Invalid phone number", "Некорректный номер телефона")
        case .quotaExceeded:
            return L10n.t("Viršytas SMS siuntimo limitas", "SMS sending limit exceeded", "Превышен лимит отправки SMS")
        }
    }
}

/// One SMS gateway. Implementations wrap Messente, Infobip or any other
/// EU-based gateway (GDPR: messages are processed inside the EU); the app
/// depends only on this protocol, so a provider can be swapped or a second one
/// added without touching a single screen.
///
/// The gateway's API key never lives in the app — it sits behind the studio's
/// own API. On a device-local build nothing is actually sent.
nonisolated protocol SMSProvider: Sendable {
    var displayName: String { get }
    /// Country where the gateway processes and stores the message.
    var jurisdiction: String { get }
    var isReachable: Bool { get }
    func send(_ message: SMSMessage) throws -> SMSDeliveryReceipt
}

/// Primary gateway. Reachable only when the studio's API is configured, which
/// is exactly where the provider's secret key belongs.
nonisolated struct MessenteProvider: SMSProvider {
    let displayName = "Messente"
    var jurisdiction: String { L10n.t("Estija, ES", "Estonia, EU", "Эстония, ЕС") }
    var isReachable: Bool { false }

    func send(_ message: SMSMessage) throws -> SMSDeliveryReceipt {
        throw SMSError.providerUnavailable
    }
}

/// Secondary gateway, used automatically when the primary one fails.
nonisolated struct InfobipProvider: SMSProvider {
    let displayName = "Infobip"
    var jurisdiction: String { L10n.t("Kroatija, ES", "Croatia, EU", "Хорватия, ЕС") }
    var isReachable: Bool { false }

    func send(_ message: SMSMessage) throws -> SMSDeliveryReceipt {
        throw SMSError.providerUnavailable
    }
}

/// Final fallback for version 1: no SMS leaves the device. The code is shown to
/// the person at the counter instead, which is honest — a studio tablet with no
/// server cannot send SMS, and pretending otherwise would be a lie in the UI.
nonisolated struct LocalDeliveryProvider: SMSProvider {
    var displayName: String { L10n.t("Kodas ekrane (be serverio)", "On-screen code (no server)", "Код на экране (без сервера)") }
    var jurisdiction: String { L10n.t("Studijos įrenginys", "Studio device", "Устройство студии") }
    let isReachable = true

    func send(_ message: SMSMessage) throws -> SMSDeliveryReceipt {
        SMSDeliveryReceipt(
            providerName: displayName,
            externalID: "LOCAL-\(message.idempotencyKey.prefix(8).uppercased())",
            acceptedAt: Date()
        )
    }
}

/// Tries each gateway in order until one accepts the message. Losing the
/// primary provider must never cost the studio its ability to sign people in.
nonisolated struct FailoverSMSService: Sendable {
    let providers: [SMSProvider]

    static let standard = FailoverSMSService(providers: [
        MessenteProvider(),
        InfobipProvider(),
        LocalDeliveryProvider(),
    ])

    var activeProvider: SMSProvider? {
        providers.first { $0.isReachable }
    }

    func send(_ message: SMSMessage) throws -> SMSDeliveryReceipt {
        var lastError: Error = SMSError.providerUnavailable
        for provider in providers {
            guard provider.isReachable else { continue }
            do {
                return try provider.send(message)
            } catch {
                lastError = error
                continue
            }
        }
        throw lastError
    }
}
