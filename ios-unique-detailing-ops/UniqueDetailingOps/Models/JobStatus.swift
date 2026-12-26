import SwiftUI

/// Lifecycle state of a detailing order:
/// Booked → Checked in (car in the studio) → Waiting / In progress → Ready → Handed over.
nonisolated enum JobStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case scheduled
    case checkedIn
    case pending
    case inProgress
    case ready
    case done

    nonisolated var id: String { rawValue }

    nonisolated var title: String {
        switch self {
        case .scheduled: return L10n.t("Užregistruotas", "Booked", "Записан")
        case .checkedIn: return L10n.t("Priimtas", "Checked in", "Принят")
        case .pending: return L10n.t("Laukia", "Waiting", "Ожидает")
        case .inProgress: return L10n.t("Vykdoma", "In progress", "В работе")
        case .ready: return L10n.t("Paruoštas", "Ready", "Готова")
        case .done: return L10n.t("Atiduotas", "Handed over", "Выдан")
        }
    }

    /// Reads the shared theme, which lives on the main actor.
    @MainActor var tint: Color {
        switch self {
        case .scheduled: return Theme.success
        case .checkedIn: return Theme.warning
        case .pending: return Theme.textSecondary
        case .inProgress: return Theme.accent
        case .ready: return Theme.success
        case .done: return Theme.success
        }
    }

    /// Background of the status pill (white text on it passes WCAG AA).
    @MainActor var fill: Color {
        switch self {
        case .scheduled, .ready, .done: return Theme.successFill
        case .checkedIn: return Theme.warningFill
        case .pending: return Theme.surfaceElevated
        case .inProgress: return Theme.accentFill
        }
    }

    /// The car has been accepted into the studio — real work or wait.
    var isInStudio: Bool {
        switch self {
        case .checkedIn, .pending, .inProgress, .ready: return true
        case .scheduled, .done: return false
        }
    }
}
