import Foundation

/// A studio client. Vehicles, orders and debts all hang off this record.
nonisolated struct Customer: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var fullName: String
    var phone: String
    var email: String = ""
    var note: String = ""
    var createdAt: Date = Date()

    var initials: String {
        let parts = fullName.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first.map(String.init) }
        return letters.joined().uppercased()
    }
}

/// A client's car. Lives inside the client, referenced by orders.
nonisolated struct Vehicle: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var customerID: UUID
    var model: String
    var plate: String
    var year: String = ""
    var color: String = ""
    /// Bundled studio photo used as a thumbnail fallback.
    var assetName: String = ""

    var displayTitle: String {
        if year.isEmpty { return model }
        return "\(model), \(year)"
    }

    /// False for an empty plate and for "—", which erasing a client's data leaves behind.
    static func hasPlate(_ plate: String) -> Bool {
        let trimmed = plate.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && trimmed != "—"
    }
}
