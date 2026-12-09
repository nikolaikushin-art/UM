import Foundation

/// Senis — tasks, reminders, notes, decisions, logged issues and the
/// conversation history. Synced between devices like every other collection,
/// with the same wire shape as the web and Android.
nonisolated struct SenisRecord: Identifiable, Codable, Hashable, Sendable {
    /// Lower case, like every id on the wire.
    var id: String = UUID().uuidString.lowercased()
    /// task | reminder | note | decision | issue | chat
    var kind: String
    var text: String
    var createdAt: Date = Date()
    var createdBy: String = ""
    var createdByID: String = ""
    var assignee: String = ""
    var dueAt: Date?
    var closedAt: Date?
    /// critical | high | normal | low
    var priority: String = "normal"
    /// open | done
    var status: String = "open"
    var jobID: String?
    var plate: String = ""
    var customerID: String?
}
