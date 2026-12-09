import Foundation

/// Device-level preferences of the studio app. Deliberately tiny: a lock, a
/// notification switch per category, the journal retention window and the
/// interface language.
nonisolated struct AppSettings: Codable, Hashable, Sendable {
    /// Requires Face ID / Touch ID (or the device passcode) to open the app.
    var isAppLockEnabled: Bool = false
    /// Notification categories the person wants to receive.
    var mutedNotificationKinds: Set<NotificationKind> = []
    /// How long operational journal entries are kept before automatic deletion.
    var auditRetentionDays: Int = 180
    /// Interface language; Lithuanian is the default.
    var language: AppLanguage = .lt
    /// Out-of-app alerts through the device's notification centre.
    var isSystemPushEnabled: Bool = false
    /// Light, dark, or follow the iPhone. The studio opens dark: the app is used
    /// in a workshop bay, and the dark palette is the designed one. The person can
    /// switch to light or back to the device setting in Studio → Appearance.
    var appearance: AppAppearance = .dark
    /// Studio sections the person pinned to the top of the control centre.
    var pinnedStudioSections: [String] = []

    func isMuted(_ kind: NotificationKind) -> Bool {
        mutedNotificationKinds.contains(kind)
    }

    /// Tolerant decoding: settings written by older builds lack the new keys.
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isAppLockEnabled = try container.decodeIfPresent(Bool.self, forKey: .isAppLockEnabled) ?? false
        mutedNotificationKinds = try container.decodeIfPresent(
            Set<NotificationKind>.self,
            forKey: .mutedNotificationKinds
        ) ?? []
        auditRetentionDays = try container.decodeIfPresent(Int.self, forKey: .auditRetentionDays) ?? 180
        language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .lt
        isSystemPushEnabled = try container.decodeIfPresent(Bool.self, forKey: .isSystemPushEnabled) ?? false
        appearance = try container.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? .dark
        pinnedStudioSections = try container.decodeIfPresent([String].self, forKey: .pinnedStudioSections) ?? []
    }

    nonisolated init(
        isAppLockEnabled: Bool = false,
        mutedNotificationKinds: Set<NotificationKind> = [],
        auditRetentionDays: Int = 180,
        language: AppLanguage = .lt,
        isSystemPushEnabled: Bool = false,
        appearance: AppAppearance = .dark,
        pinnedStudioSections: [String] = []
    ) {
        self.isAppLockEnabled = isAppLockEnabled
        self.mutedNotificationKinds = mutedNotificationKinds
        self.auditRetentionDays = auditRetentionDays
        self.language = language
        self.isSystemPushEnabled = isSystemPushEnabled
        self.appearance = appearance
        self.pinnedStudioSections = pinnedStudioSections
    }
}

extension NotificationKind: CaseIterable {
    nonisolated public static var allCases: [NotificationKind] {
        [.job, .payment, .stock, .shift, .security]
    }

    var title: String {
        switch self {
        case .job: return L10n.t("Užsakymai", "Orders", "Заказы")
        case .payment: return L10n.t("Mokėjimai ir sąskaitos", "Payments and invoices", "Оплаты и счета")
        case .stock: return L10n.t("Sandėlis", "Warehouse", "Склад")
        case .shift: return L10n.t("Pamainos", "Shifts", "Смены")
        case .security: return L10n.t("Saugumas", "Security", "Безопасность")
        }
    }

    var explanation: String {
        switch self {
        case .job:
            return L10n.t(
                "Naujos rezervacijos, priėmimai ir paruošti automobiliai.", "New bookings, check-ins and cars ready for handover.", "Новые записи, приёмка и готовность авто."
            )
        case .payment:
            return L10n.t(
                "Gauti mokėjimai, grąžinimai ir išrašytos sąskaitos.", "Payments taken, refunds and issued invoices.", "Принятые оплаты, возвраты и выставленные счета."
            )
        case .stock:
            return L10n.t("Kai baigiasi medžiaga.", "When a material is running out.", "Когда материал заканчивается.")
        case .shift:
            return L10n.t("Pamainos pradžia ir pabaiga.", "Shift start and end.", "Начало и завершение смены.")
        case .security:
            return L10n.t(
                "Prisijungimai ir veiksmai su duomenimis. Išjungti negalima.", "Sign-ins and data actions. Cannot be switched off.", "Входы в систему и действия с данными. Отключить нельзя."
            )
        }
    }

    /// Security alerts are not optional — a person must not be able to hide
    /// that someone signed in to their account.
    var isMandatory: Bool { self == .security }
}
