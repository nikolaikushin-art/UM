import Foundation

/// Check-in performed by the front desk when the car arrives: photos are added
/// to the order's "before" stage, mileage and damages are noted, the client
/// signs the service confirmation with a finger.
nonisolated struct CheckInRecord: Codable, Hashable, Sendable {
    var mileage: Int = 0
    var damageNotes: String = ""
    var signature: Data?
    var checkedAt: Date = Date()
    var receivedBy: String = ""
}

/// Handover performed when the car leaves: quick final inspection plus the
/// remaining payment collected on the spot.
nonisolated struct HandoverRecord: Codable, Hashable, Sendable {
    var inspectionDone: Bool = true
    var handedAt: Date = Date()
    var receivedBy: String = ""
}

/// Invoice issued from the order. Numbering is automatic and sequential.
nonisolated struct InvoiceRecord: Codable, Hashable, Sendable {
    var number: Int
    var issuedAt: Date = Date()
    var sentTo: String = ""
}

/// One line in the order's timeline: who checked the car in, who worked,
/// who handed it over, when money arrived. Settles every dispute.
nonisolated struct JobEvent: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var date: Date = Date()
    var title: String
    var detail: String = ""
    var actor: String = ""
}
