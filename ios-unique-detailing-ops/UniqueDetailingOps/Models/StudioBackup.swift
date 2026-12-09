import Foundation

/// A complete, restorable copy of the studio's database.
///
/// Deliberately richer than `ExportSnapshot`: an export exists so the client
/// *owns* their data, a backup exists so the studio can *come back* from a lost
/// or replaced device. A backup that cannot be restored is not a backup, so the
/// format carries its own version and is verified before anything is replaced.
///
/// Passwords are never included. Credentials live in the Keychain and are
/// re-issued by the manager after a restore — a backup file that could unlock
/// accounts would be a far bigger risk than the one it protects against.
nonisolated struct StudioBackup: Codable, Sendable {
    /// Bumped whenever the shape changes, so a future build can refuse or
    /// migrate an old file instead of silently importing nonsense.
    static let currentFormat: Int = 1

    var format: Int = StudioBackup.currentFormat
    let createdAt: Date
    let createdBy: String
    let appVersion: String

    let staff: [StaffMember]
    let customers: [Customer]
    let vehicles: [Vehicle]
    let leads: [Lead]
    let services: [ServiceItem]
    let jobs: [Job]
    let payments: [Payment]
    let inventory: [InventoryItem]
    let movements: [StockMovement]
    let shifts: [ShiftRecord]
    let consents: [ConsentRecord]
    let dataRequests: [DataRequest]
    let audit: [AuditEvent]
    let invoiceCounter: Int

    /// Human-readable summary shown before a restore overwrites anything.
    var summary: String {
        L10n.t(
            "\(jobs.count) užsakymų · \(customers.count) klientų · \(payments.count) operacijų · \(staff.count) darbuotojų", "\(jobs.count) orders · \(customers.count) clients · \(payments.count) transactions · \(staff.count) staff", "\(jobs.count) заказов · \(customers.count) клиентов · \(payments.count) операций · \(staff.count) сотрудников"
        )
    }

    /// Tolerant decoding so a backup written by an earlier build still loads.
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        format = try container.decodeIfPresent(Int.self, forKey: .format) ?? 1
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        createdBy = try container.decodeIfPresent(String.self, forKey: .createdBy) ?? ""
        appVersion = try container.decodeIfPresent(String.self, forKey: .appVersion) ?? "—"
        staff = try container.decodeIfPresent([StaffMember].self, forKey: .staff) ?? []
        customers = try container.decodeIfPresent([Customer].self, forKey: .customers) ?? []
        vehicles = try container.decodeIfPresent([Vehicle].self, forKey: .vehicles) ?? []
        leads = try container.decodeIfPresent([Lead].self, forKey: .leads) ?? []
        services = try container.decodeIfPresent([ServiceItem].self, forKey: .services) ?? []
        jobs = try container.decodeIfPresent([Job].self, forKey: .jobs) ?? []
        payments = try container.decodeIfPresent([Payment].self, forKey: .payments) ?? []
        inventory = try container.decodeIfPresent([InventoryItem].self, forKey: .inventory) ?? []
        movements = try container.decodeIfPresent([StockMovement].self, forKey: .movements) ?? []
        shifts = try container.decodeIfPresent([ShiftRecord].self, forKey: .shifts) ?? []
        consents = try container.decodeIfPresent([ConsentRecord].self, forKey: .consents) ?? []
        dataRequests = try container.decodeIfPresent([DataRequest].self, forKey: .dataRequests) ?? []
        audit = try container.decodeIfPresent([AuditEvent].self, forKey: .audit) ?? []
        invoiceCounter = try container.decodeIfPresent(Int.self, forKey: .invoiceCounter) ?? 4100
    }

    nonisolated init(
        createdAt: Date,
        createdBy: String,
        appVersion: String,
        staff: [StaffMember],
        customers: [Customer],
        vehicles: [Vehicle],
        leads: [Lead],
        services: [ServiceItem],
        jobs: [Job],
        payments: [Payment],
        inventory: [InventoryItem],
        movements: [StockMovement],
        shifts: [ShiftRecord],
        consents: [ConsentRecord],
        dataRequests: [DataRequest],
        audit: [AuditEvent],
        invoiceCounter: Int
    ) {
        self.createdAt = createdAt
        self.createdBy = createdBy
        self.appVersion = appVersion
        self.staff = staff
        self.customers = customers
        self.vehicles = vehicles
        self.leads = leads
        self.services = services
        self.jobs = jobs
        self.payments = payments
        self.inventory = inventory
        self.movements = movements
        self.shifts = shifts
        self.consents = consents
        self.dataRequests = dataRequests
        self.audit = audit
        self.invoiceCounter = invoiceCounter
    }
}

nonisolated enum BackupError: LocalizedError, Equatable {
    case notAllowed
    case unreadable
    case unsupportedFormat(Int)
    case empty

    var errorDescription: String? {
        switch self {
        case .notAllowed:
            return L10n.t("Su kopijomis dirbti gali tik vadovas.", "Only a manager may handle backups.", "Только руководитель может работать с копиями.")
        case .unreadable:
            return L10n.t(
                "Failas nepanašus į studijos atsarginę kopiją.", "This file does not look like a studio backup.", "Файл не похож на резервную копию студии."
            )
        case .unsupportedFormat(let version):
            return L10n.t(
                "Kopija sukurta naujesne programėlės versija (formatas \(version)). Atnaujinkite programėlę.", "This backup was made by a newer app version (format \(version)). Update the app.", "Копия создана более новой версией приложения (формат \(version)). Обновите приложение."
            )
        case .empty:
            return L10n.t(
                "Kopijoje nėra duomenų — atkūrimas atšauktas.", "The backup holds no data — restore cancelled.", "В копии нет данных — восстановление отменено."
            )
        }
    }
}
