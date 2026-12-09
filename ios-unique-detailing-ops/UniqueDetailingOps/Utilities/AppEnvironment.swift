import Foundation

/// Which environment this build is running in. Development and staging may load
/// demonstration data and show test accounts; production never does.
///
/// The value is derived from the build configuration, not from a runtime flag,
/// so a production binary cannot be switched into demo mode.
nonisolated enum AppEnvironment: String, Sendable, CaseIterable {
    case development
    case staging
    case production

    static let current: AppEnvironment = {
        #if DEBUG
        return .development
        #else
        // TestFlight builds ship with a sandbox receipt; the App Store build does not.
        if Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" {
            return .staging
        }
        return .production
        #endif
    }()

    var title: String {
        switch self {
        case .development: return L10n.t("Kūrimas", "Development", "Разработка")
        case .staging: return L10n.t("Testavimas", "Staging", "Тестирование")
        case .production: return L10n.t("Gamybinė aplinka", "Production", "Рабочая среда")
        }
    }

    /// Demonstration clients, orders and payments: Xcode debug builds only.
    /// TestFlight behaves exactly like the App Store build, so a tester who
    /// joins the real studio through sync can never push invented records.
    var usesDemoData: Bool { false } // no demo data in any build: logins are provided

    /// The sign-in screen lists test accounts only in debug builds.
    var showsTestAccounts: Bool { false }

    /// Verbose diagnostics. Production stays quiet so nothing sensitive leaks.
    var allowsVerboseLogging: Bool { self == .development }

    /// Outside production the OTP code is surfaced on screen, because no real
    /// SMS provider is reachable from a simulator.
    var revealsOTPForTesting: Bool { self != .production }
}
