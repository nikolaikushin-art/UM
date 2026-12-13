import Foundation

/// Every sensitive capability in the app is one permission. Views ask
/// `store.can(.paymentsRefund)` instead of comparing roles inline, so access
/// rules live in exactly one place and can be mirrored by a server later.
nonisolated enum Permission: String, CaseIterable, Sendable, Hashable {
    case ordersRead = "orders.read"
    case ordersCreate = "orders.create"
    case ordersCheckIn = "orders.checkin"
    case ordersHandover = "orders.handover"
    case ordersReopen = "orders.reopen"
    case ordersDelete = "orders.delete"

    case clientsRead = "clients.read"
    case clientsCreate = "clients.create"
    case clientsUpdate = "clients.update"

    case paymentsRead = "payments.read"
    case paymentsCreate = "payments.create"
    case paymentsRefund = "payments.refund"
    case invoicesIssue = "invoices.issue"

    case pricesRead = "prices.read"
    case pricesEdit = "prices.edit"

    case inventoryRead = "inventory.read"
    case inventoryManage = "inventory.manage"

    case teamRead = "team.read"
    case reportsRead = "reports.read"

    case auditRead = "audit.read"
    case dataExport = "data.export"
    case dataPurge = "data.purge"

    case complianceRead = "compliance.read"
    case dataRequestsManage = "datarequests.manage"

    case staffManage = "staff.manage"
    case structureManage = "structure.manage"
    case offersManage = "offers.manage"

    var title: String {
        switch self {
        case .ordersRead: return L10n.t("Užsakymų peržiūra", "View orders", "Просмотр заказов")
        case .ordersCreate: return L10n.t("Rezervacijų kūrimas", "Create bookings", "Создание записей")
        case .ordersCheckIn: return L10n.t("Automobilio priėmimas", "Car check-in", "Приёмка авто")
        case .ordersHandover: return L10n.t("Automobilio atidavimas", "Car handover", "Выдача авто")
        case .ordersReopen: return L10n.t("Grąžinimas į darbą", "Reopen work", "Возврат в работу")
        case .ordersDelete: return L10n.t("Užsakymų šalinimas", "Delete orders", "Удаление заказов")
        case .clientsRead: return L10n.t("Klientų peržiūra", "View clients", "Просмотр клиентов")
        case .clientsCreate: return L10n.t("Klientų pridėjimas", "Add clients", "Добавление клиентов")
        case .clientsUpdate: return L10n.t("Klientų redagavimas", "Edit clients", "Изменение клиентов")
        case .paymentsRead: return L10n.t("Mokėjimų peržiūra", "View payments", "Просмотр оплат")
        case .paymentsCreate: return L10n.t("Mokėjimų priėmimas", "Take payments", "Приём оплат")
        case .paymentsRefund: return L10n.t("Mokėjimų grąžinimas", "Refund payments", "Возврат оплат")
        case .invoicesIssue: return L10n.t("Sąskaitų išrašymas", "Issue invoices", "Выставление счетов")
        case .pricesRead: return L10n.t("Kainoraščio peržiūra", "View price list", "Просмотр прайса")
        case .pricesEdit: return L10n.t("Kainų keitimas", "Change prices", "Изменение цен")
        case .inventoryRead: return L10n.t("Sandėlio peržiūra", "View inventory", "Просмотр склада")
        case .inventoryManage: return L10n.t("Sandėlio valdymas", "Manage inventory", "Управление складом")
        case .teamRead: return L10n.t("Komandos peržiūra", "View team", "Просмотр команды")
        case .reportsRead: return L10n.t("Ataskaitos", "Reports", "Отчёты")
        case .auditRead: return L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий")
        case .dataExport: return L10n.t("Duomenų eksportas", "Data exported", "Выгрузка данных")
        case .dataPurge: return L10n.t("Duomenų bazės išvalymas", "Database purge", "Очистка базы")
        case .complianceRead: return L10n.t("Atitikties skydelis", "Compliance panel", "Панель соответствия")
        case .dataRequestsManage: return L10n.t("Duomenų subjektų prašymai", "Data subject requests", "Обращения субъектов данных")
        case .staffManage: return L10n.t("Darbuotojų valdymas", "Staff management", "Управление сотрудниками")
        case .structureManage: return L10n.t("Zonų ir boksų valdymas", "Manage zones and bays", "Управление зонами и боксами")
        case .offersManage: return L10n.t("Akcijų ir nuolaidų valdymas", "Manage offers and discounts", "Управление акциями и скидками")
        }
    }
}

extension StaffRole {
    /// Least privilege: each role gets exactly what the job requires.
    var permissions: Set<Permission> {
        switch self {
        case .master:
            return [.ordersRead, .inventoryRead, .teamRead]
        case .reception:
            return [
                .ordersRead, .ordersCreate, .ordersCheckIn, .ordersHandover,
                .clientsRead, .clientsCreate, .clientsUpdate,
                .paymentsRead, .paymentsCreate, .invoicesIssue,
                .pricesRead, .inventoryRead, .inventoryManage, .teamRead,
                // Reception is the front desk: it receives the request, but a
                // manager decides how it ends.
                .dataRequestsManage,
                // Staff accounts are the manager's business only.
            ]
        case .manager:
            return Set(Permission.allCases)
        }
    }

    func can(_ permission: Permission) -> Bool {
        permissions.contains(permission)
    }
}
