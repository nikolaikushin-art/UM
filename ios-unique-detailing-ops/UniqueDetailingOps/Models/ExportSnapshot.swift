import Foundation

/// Machine-readable snapshot of the whole studio database. Used by the
/// "export data" action so the client always owns a portable copy of
/// everything the app holds.
nonisolated struct ExportSnapshot: Codable, Sendable {
    let exportedAt: Date
    let exportedBy: String
    let appVersion: String
    let policyVersion: String
    let customers: [Customer]
    let vehicles: [Vehicle]
    let leads: [Lead]
    let services: [ServiceItem]
    let jobs: [Job]
    let payments: [Payment]
    let inventory: [InventoryItem]
    let shifts: [ShiftRecord]
    let consents: [ConsentRecord]
    let audit: [AuditEvent]
}

/// Everything the studio stores about a single client — the answer to a data
/// subject request, produced from their own card.
nonisolated struct ClientExtract: Codable, Sendable {
    let exportedAt: Date
    let customer: Customer
    let vehicles: [Vehicle]
    let jobs: [Job]
    let payments: [Payment]
}
