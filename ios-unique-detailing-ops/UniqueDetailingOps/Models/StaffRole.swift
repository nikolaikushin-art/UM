import Foundation

/// The three operational roles of the studio. The role decides which tabs and
/// which money data a person sees — the interface is simply shorter, never locked.
nonisolated enum StaffRole: String, Codable, CaseIterable, Sendable, Hashable {
    case master
    case reception
    case manager

    var title: String {
        switch self {
        case .master: return L10n.t("Meistras", "Technician", "Мастер")
        case .reception: return L10n.t("Administratorius", "Front desk", "Приёмка")
        case .manager: return L10n.t("Vadovas", "Manager", "Руководитель")
        }
    }

    var subtitle: String {
        switch self {
        case .master: return L10n.t("Darbai boksuose", "Work in the bays", "Работы в боксах")
        case .reception: return L10n.t("Rezervacijos, priėmimas, atidavimas, mokėjimai", "Bookings, check-in, handover, payments", "Запись, приёмка, выдача, оплаты")
        case .manager: return L10n.t("Visa studija", "The whole studio", "Студия целиком")
        }
    }

    /// Managers first in every list, then the front desk, then masters.
    var sortOrder: Int {
        switch self {
        case .manager: return 0
        case .reception: return 1
        case .master: return 2
        }
    }

    /// Masters never see prices, revenue or client debts.
    var canSeeMoney: Bool { self != .master }
    /// Only reception and the manager run the front desk: leads, check-in, payments, invoices.
    var runsFrontDesk: Bool { self != .master }
}
