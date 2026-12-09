import Foundation

/// A quantity of an inventory item consumed by a job. Writing this back
/// decrements the warehouse stock for that item.
nonisolated struct MaterialUse: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var itemID: UUID
    var name: String
    var quantity: Double
    var unit: String

    var displayQuantity: String {
        let rounded = quantity.rounded()
        if abs(quantity - rounded) < 0.01 {
            return "\(Int(rounded)) \(unit)"
        }
        return String(format: "%.1f %@", quantity, unit)
    }
}
