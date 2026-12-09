import Foundation
import CryptoKit

/// A one-time confirmation code, stored as a salted hash and never in the clear.
///
/// Used for step-up confirmation of dangerous actions (account deletion, full
/// data export) and ready to back phone sign-in when the studio's API exists.
nonisolated struct OneTimeCode: Codable, Sendable, Hashable {
    let purpose: String
    let recipient: String
    /// SHA-256 of `salt + code`. The code itself is never persisted or logged.
    let codeHash: String
    let salt: String
    let createdAt: Date
    let expiresAt: Date
    var attempts: Int
    var isConsumed: Bool

    static let lifetime: TimeInterval = 300
    static let maxAttempts = 5

    var isExpired: Bool { Date() >= expiresAt }

    var secondsRemaining: Int {
        max(Int(expiresAt.timeIntervalSinceNow.rounded(.up)), 0)
    }

    /// Generates a fresh six-digit code. The plain text is returned once, to be
    /// handed straight to the SMS gateway, and then dropped.
    static func issue(purpose: String, recipient: String) -> (record: OneTimeCode, plainCode: String) {
        var generator = SystemRandomNumberGenerator()
        let value = Int.random(in: 100_000...999_999, using: &generator)
        let plain = String(value)
        let salt = UUID().uuidString

        let record = OneTimeCode(
            purpose: purpose,
            recipient: recipient,
            codeHash: hash(plain, salt: salt),
            salt: salt,
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(lifetime),
            attempts: 0,
            isConsumed: false
        )
        return (record, plain)
    }

    /// Constant-time-ish comparison of hashes; a wrong code never reveals how
    /// wrong it was.
    func matches(_ candidate: String) -> Bool {
        let trimmed = candidate.filter(\.isNumber)
        guard trimmed.count == 6 else { return false }
        return Self.hash(trimmed, salt: salt) == codeHash
    }

    private static func hash(_ code: String, salt: String) -> String {
        let digest = SHA256.hash(data: Data((salt + code).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

nonisolated enum OTPError: LocalizedError, Equatable {
    case notRequested
    case expired
    case tooManyAttempts
    case incorrect(remaining: Int)
    case cooldown(seconds: Int)
    case deliveryFailed

    var errorDescription: String? {
        switch self {
        case .notRequested:
            return L10n.t("Pirmiausia paprašykite patvirtinimo kodo", "Request a confirmation code first", "Сначала запросите код подтверждения")
        case .expired:
            return L10n.t("Kodo galiojimas baigėsi. Paprašykite naujo", "The code has expired. Request a new one", "Срок действия кода истёк. Запросите новый")
        case .tooManyAttempts:
            return L10n.t("Per daug bandymų. Paprašykite naujo kodo", "Too many attempts. Request a new code", "Слишком много попыток. Запросите новый код")
        case .incorrect(let remaining):
            return L10n.t(
                "Neteisingas kodas. Liko bandymų: \(remaining)", "Wrong code. Attempts left: \(remaining)", "Неверный код. Осталось попыток: \(remaining)"
            )
        case .cooldown(let seconds):
            return L10n.t(
                "Naujo kodo galima paprašyti po \(seconds) s", "A new code can be requested in \(seconds) s", "Новый код можно запросить через \(seconds) сек"
            )
        case .deliveryFailed:
            return L10n.t("Nepavyko išsiųsti kodo. Bandykite vėliau", "Could not send the code. Try again later", "Не удалось отправить код. Попробуйте позже")
        }
    }
}
