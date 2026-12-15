import Foundation

/// A catalog service: the price list of the studio. Pre-fills the order's
/// price, duration and checklist. `repeatMonths` drives the repeat-visit
/// reminder for protective coatings.
nonisolated struct ServiceItem: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var price: Int
    var hours: Double
    var steps: [String]
    var assetName: String = ""
    var repeatMonths: Int? = nil
    /// The physical zone this service is done in (Studio → Price list). Older
    /// records have none; `Zones.serviceZoneID` then infers it from the name.
    var zoneId: String? = nil
}
