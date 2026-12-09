import Foundation

nonisolated enum NotificationKind: String, Codable, Sendable {
    case job
    case payment
    case stock
    case shift
    case security

    nonisolated var symbol: String {
        switch self {
        case .job: return "car.fill"
        case .payment: return "banknote.fill"
        case .stock: return "shippingbox.fill"
        case .shift: return "clock.fill"
        case .security: return "lock.shield.fill"
        }
    }

    /// Category identifier handed to the system notification centre, so an
    /// out-of-app alert lands in the same bucket as the in-app one.
    var categoryID: String { "unique.\(rawValue)" }
}

/// In-app operational alert shown in the notification centre.
nonisolated struct AppNotification: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var kind: NotificationKind
    var title: String
    var message: String
    var date: Date = Date()
    var isRead: Bool = false
}
