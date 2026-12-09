import Foundation

/// Signed-in staff account. The role decides which tabs and money data the
/// person sees — the interface is simply shorter, never locked.
nonisolated struct StaffMember: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var fullName: String
    var email: String
    var role: StaffRole = .master
    var initials: String
    /// Jobs the master aims to finish per shift; drives the profile ring gauge.
    var dailyTarget: Int = 6
    /// A person who left the studio. Their orders and journal entries stay —
    /// they belong to the studio — but they can no longer sign in.
    var isActive: Bool = true
    var createdAt: Date = Date()

    nonisolated init(
        id: UUID = UUID(),
        fullName: String,
        email: String,
        role: StaffRole = .master,
        initials: String,
        dailyTarget: Int = 6,
        isActive: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.fullName = fullName
        self.email = email
        self.role = role
        self.initials = initials
        self.dailyTarget = dailyTarget
        self.isActive = isActive
        self.createdAt = createdAt
    }

    /// Tolerant of records written before the directory became editable.
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        fullName = try container.decode(String.self, forKey: .fullName)
        email = try container.decode(String.self, forKey: .email)
        role = try container.decodeIfPresent(StaffRole.self, forKey: .role) ?? .master
        initials = try container.decodeIfPresent(String.self, forKey: .initials)
            ?? String(fullName.prefix(1)).uppercased()
        dailyTarget = try container.decodeIfPresent(Int.self, forKey: .dailyTarget) ?? 6
        isActive = try container.decodeIfPresent(Bool.self, forKey: .isActive) ?? true
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}

/// One clock-in / clock-out cycle, tied to a staff member.
nonisolated struct ShiftRecord: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    /// Nil for shifts logged by older app versions (treated as the signed-in account).
    var staffID: UUID?
    var start: Date
    var end: Date?

    var durationSeconds: Int {
        Int((end ?? Date()).timeIntervalSince(start))
    }
}
