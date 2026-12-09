import SwiftUI

/// Live strength readout under a password field: a bar plus one honest word.
struct PasswordStrengthBar: View {
    let password: String

    private var strength: Double { Validator.passwordStrength(password) }

    private var tint: Color {
        switch strength {
        case ..<0.4: return Theme.accent
        case ..<0.7: return Theme.warning
        default: return Theme.success
        }
    }

    private var label: String {
        switch strength {
        case ..<0.4: return L10n.t("silpnas", "weak", "слабый")
        case ..<0.7: return L10n.t("vidutinis", "fair", "нормальный")
        default: return L10n.t("patikimas", "strong", "надёжный")
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.surfaceElevated)
                    Capsule()
                        .fill(tint)
                        .frame(width: max(proxy.size.width * strength, 4))
                        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: strength)
                }
            }
            .frame(height: 4)

            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 74, alignment: .trailing)
        }
    }
}
