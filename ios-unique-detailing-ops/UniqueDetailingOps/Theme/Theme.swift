import SwiftUI

/// Brand design tokens for Unique Motorworks (registered colours: white,
/// red #F10D43, black — the colours of the logo).
///
/// Every token is *semantic* (`canvas`, `surface`, `textPrimary`) and every one
/// of them is a dynamic colour: the value is resolved by the system from the
/// active appearance, so a screen never names a literal black or white and the
/// light theme is a designed palette rather than an inversion of the dark one.
///
/// Dark is the studio's default — a workshop tablet lives in a dim bay — and the
/// light palette is tuned for a phone used at the reception desk in daylight.
enum Theme {
    // MARK: Palette

    static let canvas = dynamic(dark: 0x0A0A0B, light: 0xF3F3F5)
    static let surface = dynamic(dark: 0x17171B, light: 0xFFFFFF)
    static let surfaceElevated = dynamic(dark: 0x1F1F24, light: 0xEBEBF0)
    static let textPrimary = dynamic(dark: 0xF5F5F0, light: 0x101014)
    static let textSecondary = dynamic(dark: 0xA1A1A8, light: 0x5A5A62)
    static let textTertiary = dynamic(dark: 0x8A8A92, light: 0x66666E)
    static let accent = dynamic(dark: 0xF10D43, light: 0xC60A37)
    static let divider = dynamic(dark: 0x2A2A2E, light: 0xDDDDE2)
    static let success = dynamic(dark: 0x2E9E5B, light: 0x18723E)
    static let warning = dynamic(dark: 0xD98324, light: 0x965409)
    /// Fills that carry white text (status pills): contrast ≥ 4.5:1 (WCAG AA)
    /// in both palettes. Same values as web and Android.
    static let accentFill = dynamic(dark: 0xD10F38, light: 0xC60A37)
    static let successFill = dynamic(dark: 0x1F7A45, light: 0x18723E)
    static let warningFill = dynamic(dark: 0xA85F12, light: 0x965409)
    /// Informational accent for neutral system states.
    static let info = dynamic(dark: 0x4F8FD6, light: 0x1F5FA8)

    // MARK: Metrics

    static let cardRadius: CGFloat = 16
    static let controlRadius: CGFloat = 12
    static let gutter: CGFloat = 16

    // MARK: Dynamic colour plumbing

    /// Builds a colour that resolves itself from the active interface style.
    /// Used for the SwiftUI tokens above and for the UIKit chrome, so the
    /// navigation bar follows the theme without any manual re-configuration.
    static func uiDynamic(dark: UInt32, light: UInt32) -> UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .light ? UIColor(rgb: light) : UIColor(rgb: dark)
        }
    }

    private static func dynamic(dark: UInt32, light: UInt32) -> Color {
        Color(uiDynamic(dark: dark, light: light))
    }
}

/// How the app picks its appearance. `system` follows the iPhone and updates
/// live when the person flips the device switch — no relaunch.
nonisolated enum AppAppearance: String, Codable, CaseIterable, Sendable, Hashable {
    case system
    case light
    case dark

    var title: String {
        switch self {
        case .system: return L10n.t("Sistemos", "System", "Системная")
        case .light: return L10n.t("Šviesi", "Light", "Светлая")
        case .dark: return L10n.t("Tamsi", "Dark", "Тёмная")
        }
    }

    var symbol: String {
        switch self {
        case .system: return "iphone"
        case .light: return "sun.max"
        case .dark: return "moon.stars"
        }
    }

    /// Nil lets SwiftUI inherit the device setting.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension UIColor {
    fileprivate convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255.0,
            green: CGFloat((rgb >> 8) & 0xFF) / 255.0,
            blue: CGFloat(rgb & 0xFF) / 255.0,
            alpha: 1
        )
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

extension View {
    /// Standard elevated card treatment used across every screen.
    func brandCard(padding: CGFloat = 14) -> some View {
        self
            .padding(padding)
            .background(Theme.surface, in: .rect(cornerRadius: Theme.cardRadius))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cardRadius)
                    .strokeBorder(Theme.divider, lineWidth: 1)
            }
    }
}

/// Thin brand-red rule — the red of MOTORWORKS in the logo.
struct AccentRule: View {
    var width: CGFloat = 28

    var body: some View {
        Capsule()
            .fill(Theme.accent)
            .frame(width: width, height: 2)
    }
}
