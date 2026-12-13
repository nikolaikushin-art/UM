import Foundation

/// One sign-in on one device. The person can see every session of their
/// account and revoke any of them; revoking the current one signs out.
///
/// A session carries an expiry and a rotating token reference. On a local build
/// the token is a device-bound identifier held in the Keychain; when the studio
/// API arrives the same fields hold a short-lived access token and its refresh
/// counterpart, so the screens never change.
nonisolated struct SessionRecord: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var accountEmail: String
    var deviceName: String
    var platform: String
    var appVersion: String
    var startedAt: Date = Date()
    var lastActiveAt: Date = Date()
    var revokedAt: Date?
    /// When the session stops being valid and the person must sign in again.
    var expiresAt: Date = Date().addingTimeInterval(SessionRecord.lifetime)
    /// How many times the short-lived token was rotated during this session.
    var rotationCount: Int = 0
    /// Why the session ended, shown in the sessions list.
    var endReason: SessionEndReason?

    /// A sign-in lasts 30 days and slides forward with use, like Apple's own
    /// apps: day to day the app opens with Face ID or the quick code, and the
    /// full e-mail and password are needed again only after a month away.
    static let lifetime: TimeInterval = 30 * 24 * 3_600
    /// The access token is rotated every 15 minutes of activity.
    static let rotationInterval: TimeInterval = 15 * 60
    /// Idle time after which the app locks (Face ID / quick code). The session
    /// itself stays open — locking, not signing out, is what protects a phone
    /// left on the counter.
    static let idleTimeout: TimeInterval = 5 * 60

    var isExpired: Bool { Date() >= expiresAt }

    var isIdleTimedOut: Bool {
        Date().timeIntervalSince(lastActiveAt) > Self.idleTimeout
    }

    /// Active means: not revoked and not expired. Being idle locks the app
    /// but does not end the session.
    var isActive: Bool {
        revokedAt == nil && !isExpired
    }

    /// Revoked explicitly, as opposed to having simply run out.
    var isRevoked: Bool { revokedAt != nil }

    var needsRotation: Bool {
        Date().timeIntervalSince(lastActiveAt) > Self.rotationInterval
    }

    nonisolated init(
        id: UUID = UUID(),
        accountEmail: String,
        deviceName: String,
        platform: String,
        appVersion: String,
        startedAt: Date = Date(),
        lastActiveAt: Date = Date(),
        revokedAt: Date? = nil,
        expiresAt: Date? = nil,
        rotationCount: Int = 0,
        endReason: SessionEndReason? = nil
    ) {
        self.id = id
        self.accountEmail = accountEmail
        self.deviceName = deviceName
        self.platform = platform
        self.appVersion = appVersion
        self.startedAt = startedAt
        self.lastActiveAt = lastActiveAt
        self.revokedAt = revokedAt
        self.expiresAt = expiresAt ?? startedAt.addingTimeInterval(SessionRecord.lifetime)
        self.rotationCount = rotationCount
        self.endReason = endReason
    }

    /// Tolerant decoding: sessions written by older builds have no expiry.
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        accountEmail = try container.decode(String.self, forKey: .accountEmail)
        deviceName = try container.decode(String.self, forKey: .deviceName)
        platform = try container.decode(String.self, forKey: .platform)
        appVersion = try container.decode(String.self, forKey: .appVersion)
        startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt) ?? Date()
        lastActiveAt = try container.decodeIfPresent(Date.self, forKey: .lastActiveAt) ?? startedAt
        revokedAt = try container.decodeIfPresent(Date.self, forKey: .revokedAt)
        expiresAt = try container.decodeIfPresent(Date.self, forKey: .expiresAt)
            ?? startedAt.addingTimeInterval(SessionRecord.lifetime)
        rotationCount = try container.decodeIfPresent(Int.self, forKey: .rotationCount) ?? 0
        endReason = try container.decodeIfPresent(SessionEndReason.self, forKey: .endReason)
    }
}

nonisolated enum SessionEndReason: String, Codable, Sendable, Hashable {
    case signedOut
    case revoked
    case expired
    case idleTimeout

    var title: String {
        switch self {
        case .signedOut: return L10n.t("Atsijungimas", "Signed out", "Выход из системы")
        case .revoked: return L10n.t("Užbaigta rankiniu būdu", "Revoked manually", "Завершена вручную")
        case .expired: return L10n.t("Baigėsi sesijos laikas", "Session expired", "Истёк срок сессии")
        case .idleTimeout: return L10n.t("Neveiklumas", "Idle timeout", "Бездействие")
        }
    }
}
