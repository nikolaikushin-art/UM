import Foundation

/// What happened, who did it, when — the studio's tamper-evident operations log.
/// Audit records are never edited and never deleted by ordinary actions; they
/// only expire by the retention policy (see `AppStore.purgeExpiredAudit`).
nonisolated struct AuditEvent: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    /// Absolute point in time (stored as UTC, rendered in the device's zone).
    var date: Date = Date()
    var actorName: String
    var actorRole: StaffRole
    var action: AuditAction
    var object: String = ""
    var details: String = ""
    var objectID: UUID?

    nonisolated init(
        id: UUID = UUID(),
        date: Date = Date(),
        actorName: String,
        actorRole: StaffRole,
        action: AuditAction,
        object: String = "",
        details: String = "",
        objectID: UUID? = nil
    ) {
        self.id = id
        self.date = date
        self.actorName = actorName
        self.actorRole = actorRole
        self.action = action
        self.object = object
        self.details = details
        self.objectID = objectID
    }
}

nonisolated enum AuditAction: String, Codable, CaseIterable, Sendable, Hashable {
    case signIn
    case signInFailed
    case signOut
    case sessionRevoked
    case appLockChanged
    case consentGranted
    case consentRevoked
    case orderCreated
    case orderUpdated
    case orderStatusChanged
    case orderDeleted
    case checkIn
    case handover
    case paymentReceived
    case paymentRefunded
    case invoiceIssued
    case priceChanged
    case structureChanged
    case discountApplied
    case cashClosed
    case offerChanged
    case clientCreated
    case clientUpdated
    case vehicleAdded
    case leadCreated
    case leadConverted
    case leadDeleted
    case serviceAdded
    case stockChanged
    case stockOrdered
    case materialUsed
    case photoAdded
    case photoRemoved
    case dataExported
    case dataPurged
    case accountDeleted
    case codeRequested
    case codeConfirmed
    case dataRequestOpened
    case dataRequestResolved
    case languageChanged
    case staffAdded
    case staffRoleChanged
    case staffDeactivated
    case passwordChanged
    case passwordReset
    case profileUpdated
    case assistantAction

    var title: String {
        switch self {
        case .signIn: return L10n.t("Prisijungimas", "Signed in", "Вход в систему")
        case .signInFailed: return L10n.t("Nepavykęs prisijungimas", "Sign-in failed", "Неудачный вход")
        case .signOut: return L10n.t("Atsijungimas", "Signed out", "Выход из системы")
        case .sessionRevoked: return L10n.t("Sesija baigta", "Session ended", "Сессия завершена")
        case .appLockChanged: return L10n.t("Programėlės užraktas", "App lock", "Блокировка приложения")
        case .consentGranted: return L10n.t("Sutikimas gautas", "Consent granted", "Согласие получено")
        case .consentRevoked: return L10n.t("Sutikimas atšauktas", "Consent withdrawn", "Согласие отозвано")
        case .orderCreated: return L10n.t("Užsakymas sukurtas", "Order created", "Заказ создан")
        case .orderUpdated: return L10n.t("Užsakymas pakeistas", "Order updated", "Заказ изменён")
        case .orderStatusChanged: return L10n.t("Užsakymo būsena pakeista", "Order status changed", "Статус заказа изменён")
        case .orderDeleted: return L10n.t("Užsakymas pašalintas", "Order removed", "Заказ удалён")
        case .checkIn: return L10n.t("Automobilio priėmimas", "Car check-in", "Приёмка авто")
        case .handover: return L10n.t("Automobilio atidavimas", "Car handover", "Выдача авто")
        case .paymentReceived: return L10n.t("Mokėjimas gautas", "Payment received", "Оплата принята")
        case .paymentRefunded: return L10n.t("Mokėjimo grąžinimas", "Payment refund", "Возврат оплаты")
        case .invoiceIssued: return L10n.t("Sąskaita išrašyta", "Invoice issued", "Счёт выставлен")
        case .priceChanged: return L10n.t("Kaina pakeista", "Price changed", "Цена изменена")
        case .structureChanged: return L10n.t("Pakeistos zonos ir boksai", "Zones and bays changed", "Изменены зоны и боксы")
        case .discountApplied: return L10n.t("Pritaikyta nuolaida", "Discount applied", "Применена скидка")
        case .cashClosed: return L10n.t("Kasa uždaryta", "Cash drawer closed", "Касса закрыта")
        case .offerChanged: return L10n.t("Pakeista akcija", "Offer changed", "Изменена акция")
        case .clientCreated: return L10n.t("Klientas pridėtas", "Client added", "Клиент добавлен")
        case .clientUpdated: return L10n.t("Kliento kortelė pakeista", "Client card updated", "Карточка клиента изменена")
        case .vehicleAdded: return L10n.t("Automobilis pridėtas", "Car added", "Автомобиль добавлен")
        case .leadCreated: return L10n.t("Užklausa sukurta", "Lead created", "Заявка создана")
        case .leadConverted: return L10n.t("Užklausa paversta rezervacija", "Lead booked", "Заявка в запись")
        case .leadDeleted: return L10n.t("Užklausa pašalinta", "Lead deleted", "Заявка удалена")
        case .serviceAdded: return L10n.t("Paslauga pridėta", "Service added", "Услуга добавлена")
        case .stockChanged: return L10n.t("Sandėlio judėjimas", "Stock movement", "Движение по складу")
        case .stockOrdered: return L10n.t("Užsakymas tiekėjui", "Supplier order", "Заказ поставщику")
        case .materialUsed: return L10n.t("Medžiagos nurašymas", "Material write-off", "Списание материала")
        case .photoAdded: return L10n.t("Nuotrauka pridėta", "Photo added", "Фото добавлено")
        case .photoRemoved: return L10n.t("Nuotrauka pašalinta", "Photo removed", "Фото удалено")
        case .dataExported: return L10n.t("Duomenų eksportas", "Data exported", "Выгрузка данных")
        case .dataPurged: return L10n.t("Duomenų bazės išvalymas", "Database purge", "Очистка базы")
        case .accountDeleted: return L10n.t("Paskyra pašalinta", "Account deleted", "Аккаунт удалён")
        case .codeRequested: return L10n.t("Paprašytas patvirtinimo kodas", "Confirmation code requested", "Запрошен код подтверждения")
        case .codeConfirmed: return L10n.t("Kodas patvirtintas", "Code confirmed", "Код подтверждён")
        case .dataRequestOpened: return L10n.t("Prašymas priimtas", "Request received", "Обращение принято")
        case .dataRequestResolved: return L10n.t("Prašymas užbaigtas", "Request closed", "Обращение закрыто")
        case .languageChanged: return L10n.t("Sąsajos kalba pakeista", "Interface language changed", "Язык интерфейса изменён")
        case .staffAdded: return L10n.t("Darbuotojas pridėtas", "Staff member added", "Сотрудник добавлен")
        case .staffRoleChanged: return L10n.t("Rolė pakeista", "Role changed", "Роль изменена")
        case .staffDeactivated: return L10n.t("Prieiga uždaryta", "Access closed", "Доступ закрыт")
        case .passwordChanged: return L10n.t("Slaptažodis pakeistas", "Password changed", "Пароль изменён")
        case .passwordReset: return L10n.t("Slaptažodį atstatė vadovas", "Password reset by manager", "Пароль сброшен руководителем")
        case .profileUpdated: return L10n.t("Studijos rekvizitai pakeisti", "Studio details changed", "Реквизиты студии изменены")
        case .assistantAction: return L10n.t("Senio veiksmas", "Senis action", "Действие Сениса")
        }
    }

    var symbol: String {
        switch self {
        case .signIn, .signOut, .sessionRevoked: return "person.badge.key"
        case .signInFailed: return "exclamationmark.shield"
        case .appLockChanged: return "lock.shield"
        case .consentGranted, .consentRevoked: return "checkmark.seal"
        case .orderCreated, .orderUpdated, .orderStatusChanged, .orderDeleted: return "list.bullet.rectangle"
        case .checkIn: return "car.front.waves.up"
        case .handover: return "car.front.waves.down"
        case .paymentReceived: return "banknote"
        case .paymentRefunded: return "arrow.uturn.backward.circle"
        case .invoiceIssued: return "doc.text"
        case .priceChanged: return "eurosign.circle"
        case .structureChanged: return "square.grid.3x2"
        case .discountApplied, .offerChanged: return "percent"
        case .cashClosed: return "banknote"
        case .clientCreated: return "person.crop.circle.badge.plus"
        case .clientUpdated: return "person.text.rectangle"
        case .vehicleAdded: return "car.badge.plus"
        case .leadCreated, .leadConverted, .leadDeleted: return "tray.and.arrow.down"
        case .serviceAdded: return "tag.circle"
        case .stockChanged: return "shippingbox"
        case .stockOrdered: return "cart"
        case .materialUsed: return "drop.triangle"
        case .photoAdded, .photoRemoved: return "photo"
        case .dataExported: return "square.and.arrow.up"
        case .dataPurged, .accountDeleted: return "trash"
        case .codeRequested, .codeConfirmed: return "number.square"
        case .dataRequestOpened, .dataRequestResolved: return "envelope.badge.shield.half.filled"
        case .languageChanged: return "globe"
        case .staffAdded: return "person.badge.plus"
        case .staffRoleChanged: return "person.2.badge.gearshape"
        case .staffDeactivated: return "person.badge.minus"
        case .passwordChanged, .passwordReset: return "key.horizontal"
        case .profileUpdated: return "building.2"
        case .assistantAction: return "sparkles"
        }
    }

    /// Security-relevant events are highlighted in the journal.
    var isSecurity: Bool {
        switch self {
        case .signIn, .signInFailed, .signOut, .sessionRevoked, .appLockChanged,
             .consentGranted, .consentRevoked, .dataExported, .dataPurged, .accountDeleted,
             .paymentRefunded, .codeRequested, .codeConfirmed,
             .dataRequestOpened, .dataRequestResolved,
             .staffAdded, .staffRoleChanged, .staffDeactivated,
             .passwordChanged, .passwordReset, .profileUpdated:
            return true
        default:
            return false
        }
    }

    /// Journal filter buckets.
    var group: AuditGroup {
        switch self {
        case .signIn, .signInFailed, .signOut, .sessionRevoked, .appLockChanged,
             .consentGranted, .consentRevoked, .dataExported, .dataPurged, .accountDeleted,
             .codeRequested, .codeConfirmed, .dataRequestOpened, .dataRequestResolved,
             .languageChanged, .staffAdded, .staffRoleChanged, .staffDeactivated,
             .passwordChanged, .passwordReset, .profileUpdated:
            return .security
        case .paymentReceived, .paymentRefunded, .invoiceIssued, .priceChanged, .discountApplied, .offerChanged, .cashClosed:
            return .money
        default:
            return .operations
        }
    }
}

nonisolated enum AuditGroup: String, CaseIterable, Sendable, Hashable {
    case all
    case operations
    case money
    case security

    var title: String {
        switch self {
        case .all: return L10n.t("Visi", "All", "Все")
        case .operations: return L10n.t("Operacijos", "Operations", "Операции")
        case .money: return L10n.t("Pinigai", "Money", "Деньги")
        case .security: return L10n.t("Prieiga", "Access", "Доступ")
        }
    }
}
