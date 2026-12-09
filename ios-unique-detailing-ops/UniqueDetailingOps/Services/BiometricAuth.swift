import Foundation
import LocalAuthentication

/// Thin wrapper over the system biometric prompt. The app never receives or
/// stores biometric data — iOS answers with a yes or a no and nothing else.
nonisolated struct BiometricAuth: Sendable {
    enum Kind {
        case faceID
        case touchID
        case passcode
        case none

        var title: String {
            switch self {
            case .faceID: return "Face ID"
            case .touchID: return "Touch ID"
            case .passcode: return L10n.t("Įrenginio kodas", "Device passcode", "Код-пароль устройства")
            case .none: return L10n.t("Nepasiekiama", "Unavailable", "Недоступно")
            }
        }

        var symbol: String {
            switch self {
            case .faceID: return "faceid"
            case .touchID: return "touchid"
            case .passcode: return "lock.fill"
            case .none: return "lock.slash"
            }
        }
    }

    /// What this particular device can offer.
    static func available() -> Kind {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            switch context.biometryType {
            case .faceID: return .faceID
            case .touchID: return .touchID
            default: return .passcode
            }
        }
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            return .passcode
        }
        return .none
    }

    /// Asks the system to confirm the person. Falls back to the device passcode.
    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = L10n.t("Atšaukti", "Cancel", "Отмена")
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }
}
