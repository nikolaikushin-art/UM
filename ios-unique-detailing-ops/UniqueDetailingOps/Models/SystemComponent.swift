import Foundation

/// State of one system component. There is no "everything is fine" default:
/// a component reports `.notConfigured` until something real backs it, so the
/// control centre can never claim a capability the studio does not have.
nonisolated enum ComponentState: String, Sendable, Hashable {
    case operational
    case degraded
    case unavailable
    case notConfigured

    var title: String {
        switch self {
        case .operational: return L10n.t("Veikia", "Operational", "Работает")
        case .degraded: return L10n.t("Ribota", "Degraded", "Ограничено")
        case .unavailable: return L10n.t("Nepasiekiama", "Unavailable", "Недоступно")
        case .notConfigured: return L10n.t("Neprijungta", "Not configured", "Не подключено")
        }
    }

    var symbol: String {
        switch self {
        case .operational: return "checkmark.circle.fill"
        case .degraded: return "exclamationmark.triangle.fill"
        case .unavailable: return "xmark.octagon.fill"
        case .notConfigured: return "minus.circle"
        }
    }

    /// Only a genuinely working component counts towards the headline.
    var isHealthy: Bool { self == .operational }
}

/// One row of the system status panel.
nonisolated struct SystemComponent: Identifiable, Sendable, Hashable {
    let id: String
    let title: String
    let state: ComponentState
    /// Plain-language explanation of *why* it is in this state.
    let detail: String
    let symbol: String
    /// What the person can do right here to make it work, if anything.
    var action: ComponentAction? = nil
}

/// One-tap fixes offered on the status panel.
nonisolated enum ComponentAction: String, Sendable, Hashable {
    case enableNotifications
    case connectSync
    case backupNow

    var title: String {
        switch self {
        case .enableNotifications: return L10n.t("Įjungti pranešimus", "Turn on notifications", "Включить уведомления")
        case .connectSync: return L10n.t("Susieti su studijos serveriu", "Connect to the studio server", "Подключить к серверу студии")
        case .backupNow: return L10n.t("Sukurti kopiją dabar", "Back up now", "Создать копию сейчас")
        }
    }
}

/// Severity of something the control centre wants a human to look at.
nonisolated enum AlertSeverity: String, Sendable, Hashable, Comparable {
    case info
    case low
    case medium
    case high
    case critical

    var title: String {
        switch self {
        case .info: return L10n.t("Informacija", "Info", "Информация")
        case .low: return L10n.t("Žema", "Low", "Низкая")
        case .medium: return L10n.t("Vidutinė", "Medium", "Средняя")
        case .high: return L10n.t("Aukšta", "High", "Высокая")
        case .critical: return L10n.t("Kritinė", "Critical", "Критическая")
        }
    }

    private var rank: Int {
        switch self {
        case .info: return 0
        case .low: return 1
        case .medium: return 2
        case .high: return 3
        case .critical: return 4
        }
    }

    nonisolated static func < (lhs: AlertSeverity, rhs: AlertSeverity) -> Bool {
        lhs.rank < rhs.rank
    }
}

/// Something that requires attention, derived from real studio data.
/// Never fabricated: if the studio has no problems, the list is empty and the
/// control centre says so plainly.
nonisolated struct StudioAlert: Identifiable, Sendable, Hashable {
    let id: String
    let severity: AlertSeverity
    let title: String
    let detail: String
    /// Which part of the system raised it.
    let source: StudioGroup
    /// Where tapping it leads, when a screen can act on it.
    let destination: StudioDestination?
    let symbol: String
}
