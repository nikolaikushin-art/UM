import Foundation

/// An incoming request that has not become an order yet: name, phone, car,
/// service of interest and an optional callback time. Deliberately flat —
/// no funnel, no stages. One tap on "Book" turns it into a client + order.
nonisolated struct Lead: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var fullName: String
    var phone: String
    var vehicleModel: String = ""
    var serviceName: String = ""
    var source: LeadSource = .phone
    var callbackAt: Date?
    var note: String = ""
    var createdAt: Date = Date()
    var isConverted: Bool = false
    var convertedJobID: UUID?
}

/// Where an incoming request came from. Messenger integrations are deliberately
/// absent: the studio works through calls, its own site and word of mouth.
nonisolated enum LeadSource: String, Codable, CaseIterable, Sendable, Hashable {
    case phone
    case site
    case instagram
    case referral
    case walkIn
    case repeatVisit

    /// Records written by earlier builds may name a source that no longer
    /// exists; they are read back as a phone call rather than failing to load.
    nonisolated init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = LeadSource(rawValue: raw) ?? .phone
    }

    var title: String {
        switch self {
        case .phone: return L10n.t("Telefonas", "Phone", "Телефон")
        case .site: return L10n.t("Svetainė", "Website", "Сайт")
        case .instagram: return L10n.t("Soc. tinklai", "Social", "Соцсети")
        case .referral: return L10n.t("Rekomendacija", "Referral", "Рекомендация")
        case .walkIn: return L10n.t("Atvyko pats", "Walk-in", "Приехал сам")
        case .repeatVisit: return L10n.t("Pakartotinis vizitas", "Returning", "Повторный визит")
        }
    }

    var symbol: String {
        switch self {
        case .phone: return "phone.fill"
        case .site: return "globe"
        case .instagram: return "camera.fill"
        case .referral: return "person.2.fill"
        case .walkIn: return "car.fill"
        case .repeatVisit: return "arrow.triangle.2.circlepath"
        }
    }
}
