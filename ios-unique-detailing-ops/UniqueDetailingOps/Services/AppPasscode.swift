import CryptoKit
import Foundation

/// The quick-unlock code: 6 digits chosen by the person on this device, so the
/// app opens like a banking app — Face ID or the code — instead of the full
/// e-mail and password every time. Only a salted SHA-256 hash is kept, in the
/// Keychain, and it is tied to one account on one device.
nonisolated struct AppPasscode: Codable, Hashable, Sendable {
    var email: String
    var salt: String
    var hash: String

    static let length = 6
    /// Wrong codes in a row before the app falls back to the full sign-in.
    static let maxAttempts = 5

    enum Problem: Error, LocalizedError, Sendable {
        case length, trivial, mismatch

        var errorDescription: String? {
            switch self {
            case .length: return L10n.t("Kodas turi būti iš 6 skaitmenų.", "The code must be 6 digits.", "Код должен состоять из 6 цифр.")
            case .trivial: return L10n.t("Per lengvas kodas. Nenaudokite 123456 ar vienodų skaitmenų.", "Too easy to guess. Avoid 123456 or repeated digits.", "Слишком простой код. Не используйте 123456 или одинаковые цифры.")
            case .mismatch: return L10n.t("Kodai nesutampa.", "The codes do not match.", "Коды не совпадают.")
            }
        }
    }

    /// Rejects codes anyone would try first.
    static func problem(_ code: String) -> Problem? {
        guard code.count == length, code.allSatisfy(\.isNumber) else { return .length }
        let digits = code.compactMap { $0.wholeNumberValue }
        if Set(digits).count == 1 { return .trivial }
        let steps = zip(digits, digits.dropFirst()).map { $1 - $0 }
        if steps.allSatisfy({ $0 == 1 }) || steps.allSatisfy({ $0 == -1 }) { return .trivial }
        return nil
    }

    static func make(_ code: String, email: String) -> AppPasscode {
        let salt = UUID().uuidString
        return AppPasscode(email: email.lowercased(), salt: salt, hash: digest(code, salt: salt))
    }

    func matches(_ code: String) -> Bool {
        Self.digest(code, salt: salt) == hash
    }

    private static func digest(_ code: String, salt: String) -> String {
        SHA256.hash(data: Data((salt + ":" + code).utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
